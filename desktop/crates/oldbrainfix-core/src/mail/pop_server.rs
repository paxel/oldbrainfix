//! The [`MailServer`] over POP3 with TLS (obf-1372), as the Dart core's
//! `PopMailServer`: USER and PASS, LIST, RETR and DELE, nothing more,
//! over the TLS the IMAP one has. POP3 has no folders: a Mail fetched is
//! deleted, and the server lets it go only when the session ends with
//! QUIT, so a fetch that breaks off loses nothing. Nothing is logged,
//! the password least of all. [`TlsMailServer`] picks IMAP or POP3 as
//! the setup says.

use std::io::{BufRead, BufReader, Write};
use std::sync::Arc;
use std::time::Duration;

use rustls::ClientConfig;

use super::imap_server::{TIMEOUT, Tls, tls_to};
use super::{
    ImapMailServer, MailFolder, MailOnServer, MailProblem, MailProtocol, MailServer,
    MailServerError, MailboxSetup, ServerResult,
};
use crate::error::Result;

/// A mailbox reached over POP3S.
pub struct PopMailServer {
    config: Arc<ClientConfig>,
    timeout: Duration,
    session: Option<BufReader<Tls>>,
}

impl PopMailServer {
    /// One that checks certificates as `config` says, as
    /// [`ImapMailServer::with_config`].
    pub fn with_config(config: Arc<ClientConfig>) -> PopMailServer {
        PopMailServer {
            config,
            timeout: TIMEOUT,
            session: None,
        }
    }

    fn session(&mut self) -> ServerResult<&mut BufReader<Tls>> {
        self.session
            .as_mut()
            .ok_or_else(|| MailServerError::new(MailProblem::Unreachable, "not connected"))
    }

    /// Sends `line` and reads its answer; a refusal while `login` is one
    /// of the username and password.
    fn command(&mut self, line: &str, login: bool) -> ServerResult<()> {
        let session = self.session()?;
        let sent = session
            .get_mut()
            .write_all(format!("{line}\r\n").as_bytes())
            .and_then(|()| session.get_mut().flush());
        sent.map_err(|e| broke(&e))?;
        let what = if login {
            "login"
        } else {
            line.split(' ').next().unwrap_or(line)
        };
        answer(session, what, login)
    }

    /// The lines of a multi-line answer up to the lone ".", their leading
    /// dots unstuffed, each ending in CRLF.
    fn lines(&mut self) -> ServerResult<Vec<u8>> {
        let session = self.session()?;
        let mut out = Vec::new();
        loop {
            let line = read_line(session)?;
            if line == b"." {
                break;
            }
            out.extend_from_slice(line.strip_prefix(b".").unwrap_or(&line));
            out.extend_from_slice(b"\r\n");
        }
        Ok(out)
    }
}

/// `e` as a [`MailServerError`]: a TLS failure is one of trust, the rest
/// one of reach.
fn broke(e: &std::io::Error) -> MailServerError {
    let tls = e
        .get_ref()
        .is_some_and(|inner| inner.downcast_ref::<rustls::Error>().is_some());
    if tls {
        MailServerError::new(MailProblem::Certificate, "the server was not trusted")
    } else {
        MailServerError::new(MailProblem::Unreachable, "the connection broke")
    }
}

/// The next line without its CRLF.
fn read_line(session: &mut BufReader<Tls>) -> ServerResult<Vec<u8>> {
    let mut line = Vec::new();
    let read = session
        .read_until(b'\n', &mut line)
        .map_err(|e| broke(&e))?;
    if read == 0 || !line.ends_with(b"\r\n") {
        return Err(MailServerError::new(
            MailProblem::Unreachable,
            "the connection broke",
        ));
    }
    line.truncate(line.len().saturating_sub(2));
    Ok(line)
}

/// Reads one answer line: `+OK` goes on, `-ERR` is refused.
fn answer(session: &mut BufReader<Tls>, what: &str, login: bool) -> ServerResult<()> {
    let line = read_line(session)?;
    if line.starts_with(b"+OK") {
        return Ok(());
    }
    // What follows -ERR is the server's own sentence (obf-1399).
    let text = String::from_utf8_lossy(&line);
    let said = text.strip_prefix("-ERR").unwrap_or(&text);
    if login {
        return Err(MailServerError::refused(
            MailProblem::Login,
            "login refused",
            said,
        ));
    }
    Err(MailServerError::refused(
        MailProblem::Server,
        &format!("{what} refused"),
        said,
    ))
}

impl MailServer for PopMailServer {
    fn open(&mut self, setup: &MailboxSetup) -> ServerResult<()> {
        self.close();
        let password = setup
            .password
            .as_deref()
            .filter(|p| !p.is_empty())
            .ok_or_else(|| MailServerError::new(MailProblem::NotSetUp, "no password"))?;
        let mut session = BufReader::new(tls_to(&self.config, self.timeout, setup)?);
        answer(&mut session, "greeting", false)?;
        self.session = Some(session);
        self.command(&format!("USER {}", setup.username), true)?;
        self.command(&format!("PASS {password}"), true)
    }

    fn folders(&mut self) -> ServerResult<Vec<MailFolder>> {
        Ok(Vec::new())
    }

    fn create_folder(&mut self, _name: &str) -> ServerResult<()> {
        Err(MailServerError::new(
            MailProblem::Server,
            "POP3 has no folders",
        ))
    }

    fn inbox(&mut self) -> ServerResult<Vec<MailOnServer>> {
        self.command("LIST", false)?;
        let listed = self.lines()?;
        Ok(String::from_utf8_lossy(&listed)
            .split("\r\n")
            .filter_map(|line| {
                let mut parts = line.split_whitespace();
                let uid = parts.next()?.parse().ok()?;
                let size = parts.next()?.parse().unwrap_or(0);
                Some(MailOnServer { uid, size })
            })
            .collect())
    }

    fn fetch(&mut self, uid: u32) -> ServerResult<Vec<u8>> {
        self.command(&format!("RETR {uid}"), false)?;
        self.lines()
    }

    fn move_to(&mut self, _uid: u32, _folder: &str) -> ServerResult<()> {
        Err(MailServerError::new(
            MailProblem::Server,
            "POP3 has no folders",
        ))
    }

    fn delete(&mut self, uid: u32) -> ServerResult<()> {
        self.command(&format!("DELE {uid}"), false)
    }

    fn close(&mut self) {
        if self.session.is_some() {
            // QUIT lets the server delete what DELE marked; its +OK is
            // awaited, so the deletes are done when the fetch ends.
            // Closing never fails the fetch.
            let _quit = self.command("QUIT", false);
        }
        self.session = None;
    }
}

/// The app's [`MailServer`] (obf-1372): IMAP or POP3 as the setup it is
/// opened with says, each over TLS, as the Dart core's `TlsMailServer`.
pub struct TlsMailServer {
    config: Arc<ClientConfig>,
    server: Option<Box<dyn MailServer + Send>>,
}

impl TlsMailServer {
    /// One that trusts the certificates of the public roots, as the app
    /// does.
    pub fn new() -> Result<TlsMailServer> {
        Ok(TlsMailServer::with_config(ImapMailServer::new()?.config()))
    }

    /// One that checks certificates as `config` says: only tests pass one.
    pub fn with_config(config: Arc<ClientConfig>) -> TlsMailServer {
        TlsMailServer {
            config,
            server: None,
        }
    }

    fn server(&mut self) -> ServerResult<&mut Box<dyn MailServer + Send>> {
        self.server
            .as_mut()
            .ok_or_else(|| MailServerError::new(MailProblem::Unreachable, "not connected"))
    }
}

impl MailServer for TlsMailServer {
    fn open(&mut self, setup: &MailboxSetup) -> ServerResult<()> {
        self.close();
        let config = self.config.clone();
        let server: Box<dyn MailServer + Send> = match setup.protocol {
            MailProtocol::Imap => Box::new(ImapMailServer::with_config(config)),
            MailProtocol::Pop3 => Box::new(PopMailServer::with_config(config)),
        };
        self.server.insert(server).open(setup)
    }

    fn folders(&mut self) -> ServerResult<Vec<MailFolder>> {
        self.server()?.folders()
    }

    fn create_folder(&mut self, name: &str) -> ServerResult<()> {
        self.server()?.create_folder(name)
    }

    fn inbox(&mut self) -> ServerResult<Vec<MailOnServer>> {
        self.server()?.inbox()
    }

    fn fetch(&mut self, uid: u32) -> ServerResult<Vec<u8>> {
        self.server()?.fetch(uid)
    }

    fn move_to(&mut self, uid: u32, folder: &str) -> ServerResult<()> {
        self.server()?.move_to(uid, folder)
    }

    fn delete(&mut self, uid: u32) -> ServerResult<()> {
        self.server()?.delete(uid)
    }

    fn close(&mut self) {
        if let Some(mut server) = self.server.take() {
            server.close();
        }
    }
}
