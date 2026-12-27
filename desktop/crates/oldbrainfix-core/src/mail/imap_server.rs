//! The [`MailServer`] over IMAP with TLS (obf-1323, ADR 0089), as the
//! Dart core's `ImapMailServer`: the `imap` crate without its own TLS,
//! run over `rustls` with the roots `ureq` already brings, the server's
//! certificate checked against them and its name. Nothing is logged, the
//! password least of all.

use std::net::{TcpStream, ToSocketAddrs};
use std::sync::Arc;
use std::time::Duration;

use rustls::pki_types::ServerName;
use rustls::{ClientConfig, ClientConnection, RootCertStore, StreamOwned};

use super::{
    MailFolder, MailOnServer, MailProblem, MailServer, MailServerError, MailboxSetup, ServerResult,
};
use crate::error::{Error, Result};

pub(super) type Tls = StreamOwned<ClientConnection, TcpStream>;

/// How long connecting may take, and each answer of the server.
pub(super) const TIMEOUT: Duration = Duration::from_secs(30);

/// A mailbox reached over IMAPS.
pub struct ImapMailServer {
    config: Arc<ClientConfig>,
    timeout: Duration,
    session: Option<::imap::Session<Tls>>,
    moves: bool,
    uid_plus: bool,
}

impl ImapMailServer {
    /// One that trusts the certificates of the public roots, as the app
    /// does.
    pub fn new() -> Result<ImapMailServer> {
        let roots = RootCertStore {
            roots: webpki_roots::TLS_SERVER_ROOTS.to_vec(),
        };
        #[expect(
            deprecated,
            reason = "the provider the LAN's TLS and ureq's already run on"
        )]
        let provider = Arc::new(rustls::crypto::ring::default_provider());
        let config = ClientConfig::builder_with_provider(provider)
            .with_safe_default_protocol_versions()
            .map_err(|e| Error::Invalid(format!("tls: {e}")))?
            .with_root_certificates(roots)
            .with_no_client_auth();
        Ok(ImapMailServer::with_config(Arc::new(config)))
    }

    /// One that checks certificates as `config` says: only tests pass
    /// one, to trust a test server's own certificate.
    pub fn with_config(config: Arc<ClientConfig>) -> ImapMailServer {
        ImapMailServer {
            config,
            timeout: TIMEOUT,
            session: None,
            moves: false,
            uid_plus: false,
        }
    }

    fn session(&mut self) -> ServerResult<&mut ::imap::Session<Tls>> {
        self.session
            .as_mut()
            .ok_or_else(|| MailServerError::new(MailProblem::Unreachable, "not connected"))
    }

    /// The TLS connection to `setup`'s server, its handshake still to
    /// come with the first read.
    fn connect(&self, setup: &MailboxSetup) -> ServerResult<Tls> {
        tls_to(&self.config, self.timeout, setup)
    }

    /// The config its certificates are checked by.
    pub(super) fn config(&self) -> Arc<ClientConfig> {
        self.config.clone()
    }
}

/// The TLS connection to `setup`'s server, checked as `config` says, its
/// handshake still to come with the first read: shared by IMAP and POP3.
pub(super) fn tls_to(
    config: &Arc<ClientConfig>,
    timeout: Duration,
    setup: &MailboxSetup,
) -> ServerResult<Tls> {
    let unreachable =
        |_| MailServerError::new(MailProblem::Unreachable, "the server was not reached");
    let addresses = (setup.host.as_str(), setup.port)
        .to_socket_addrs()
        .map_err(unreachable)?;
    let mut socket = None;
    for address in addresses {
        if let Ok(s) = TcpStream::connect_timeout(&address, timeout) {
            socket = Some(s);
            break;
        }
    }
    let socket = socket.ok_or_else(|| {
        MailServerError::new(MailProblem::Unreachable, "the server was not reached")
    })?;
    socket
        .set_read_timeout(Some(timeout))
        .map_err(unreachable)?;
    socket
        .set_write_timeout(Some(timeout))
        .map_err(unreachable)?;
    let name = ServerName::try_from(setup.host.clone())
        .map_err(|_| MailServerError::new(MailProblem::Unreachable, "no server of that name"))?;
    let connection = ClientConnection::new(config.clone(), name).map_err(|_| {
        MailServerError::new(MailProblem::Certificate, "the server was not trusted")
    })?;
    Ok(StreamOwned::new(connection, socket))
}

/// `e` as a [`MailServerError`]: a TLS failure is one of trust, a
/// connection's failure one of reach, the rest the server's.
fn told(e: ::imap::Error) -> MailServerError {
    match e {
        ::imap::Error::Io(io) => {
            let tls = io
                .get_ref()
                .is_some_and(|inner| inner.downcast_ref::<rustls::Error>().is_some());
            if tls {
                MailServerError::new(MailProblem::Certificate, "the server was not trusted")
            } else {
                MailServerError::new(MailProblem::Unreachable, "the connection broke")
            }
        }
        ::imap::Error::ConnectionLost => {
            MailServerError::new(MailProblem::Unreachable, "the connection broke")
        }
        ::imap::Error::No(why) => {
            MailServerError::refused(MailProblem::Server, &why.information, &why.information)
        }
        ::imap::Error::Bad(why) => {
            MailServerError::refused(MailProblem::Server, &why.information, &why.information)
        }
        _ => MailServerError::new(MailProblem::Server, "an answer that does not read"),
    }
}

/// `uids`, sorted, as an IMAP set: runs as ranges, `1:3,7`.
fn uid_set(uids: &[u32]) -> String {
    let mut out: Vec<String> = Vec::new();
    let mut run: Option<(u32, u32)> = None;
    for &uid in uids {
        run = match run {
            Some((from, to)) if to.checked_add(1) == Some(uid) => Some((from, uid)),
            Some(done) => {
                out.push(range(done));
                Some((uid, uid))
            }
            None => Some((uid, uid)),
        };
    }
    if let Some(done) = run {
        out.push(range(done));
    }
    out.join(",")
}

fn range((from, to): (u32, u32)) -> String {
    if from == to {
        from.to_string()
    } else {
        format!("{from}:{to}")
    }
}

impl MailServer for ImapMailServer {
    fn open(&mut self, setup: &MailboxSetup) -> ServerResult<()> {
        self.close();
        let password = setup
            .password
            .as_deref()
            .filter(|p| !p.is_empty())
            .ok_or_else(|| MailServerError::new(MailProblem::NotSetUp, "no password"))?;
        let mut client = ::imap::Client::new(self.connect(setup)?);
        client.read_greeting().map_err(told)?;
        let mut session = client
            .login(&setup.username, password)
            .map_err(|(e, _)| match e {
                ::imap::Error::No(why) => {
                    MailServerError::refused(MailProblem::Login, "login refused", &why.information)
                }
                ::imap::Error::Bad(why) => {
                    MailServerError::refused(MailProblem::Login, "login refused", &why.information)
                }
                other => told(other),
            })?;
        let (moves, uid_plus) = {
            let capabilities = session.capabilities().map_err(told)?;
            (
                capabilities.has_str("MOVE"),
                capabilities.has_str("UIDPLUS"),
            )
        };
        self.moves = moves;
        self.uid_plus = uid_plus;
        self.session = Some(session);
        Ok(())
    }

    fn folders(&mut self) -> ServerResult<Vec<MailFolder>> {
        let names = self.session()?.list(Some(""), Some("*")).map_err(told)?;
        Ok(names
            .iter()
            .map(|n| MailFolder {
                name: n.name().to_string(),
                delimiter: n.delimiter().filter(|d| !d.is_empty()).map(str::to_string),
            })
            .collect())
    }

    fn create_folder(&mut self, name: &str) -> ServerResult<()> {
        self.session()?.create(name).map_err(told)
    }

    fn inbox(&mut self) -> ServerResult<Vec<MailOnServer>> {
        let session = self.session()?;
        session.select("INBOX").map_err(told)?;
        let mut uids: Vec<u32> = session
            .uid_search("UNDELETED")
            .map_err(told)?
            .into_iter()
            .collect();
        uids.sort_unstable();
        if uids.is_empty() {
            return Ok(Vec::new());
        }
        let fetched = session
            .uid_fetch(uid_set(&uids), "(UID RFC822.SIZE)")
            .map_err(told)?;
        let sizes: std::collections::HashMap<u32, u64> = fetched
            .iter()
            .filter_map(|f| Some((f.uid?, u64::from(f.size.unwrap_or(0)))))
            .collect();
        let _drained = session.take_all_unsolicited().count();
        Ok(uids
            .into_iter()
            .map(|uid| MailOnServer {
                uid,
                size: sizes.get(&uid).copied().unwrap_or(0),
            })
            .collect())
    }

    fn fetch(&mut self, uid: u32) -> ServerResult<Vec<u8>> {
        let session = self.session()?;
        let fetched = session
            .uid_fetch(uid.to_string(), "BODY.PEEK[]")
            .map_err(told)?;
        let _drained = session.take_all_unsolicited().count();
        fetched
            .iter()
            .find_map(|f| f.body().map(<[u8]>::to_vec))
            .ok_or_else(|| MailServerError::new(MailProblem::Server, "no such Mail"))
    }

    fn move_to(&mut self, uid: u32, folder: &str) -> ServerResult<()> {
        let (moves, uid_plus) = (self.moves, self.uid_plus);
        let session = self.session()?;
        let one = uid.to_string();
        if moves {
            session.uid_mv(&one, folder).map_err(told)?;
        } else {
            // The imap crate quotes the folder for UID MOVE but sends it as
            // is for UID COPY, and "Old Brain Fix" holds spaces.
            let quoted = format!("\"{}\"", folder.replace('\\', "\\\\").replace('"', "\\\""));
            session.uid_copy(&one, &quoted).map_err(told)?;
            session
                .uid_store(&one, "+FLAGS.SILENT (\\Deleted)")
                .map_err(told)?;
            // Only this Mail: a bare EXPUNGE would take every Mail another
            // app marked deleted with it. Without UIDPLUS it stays marked,
            // and the inbox's search leaves it out.
            if uid_plus {
                session.uid_expunge(&one).map_err(told)?;
            }
        }
        let _drained = session.take_all_unsolicited().count();
        Ok(())
    }

    fn delete(&mut self, uid: u32) -> ServerResult<()> {
        let uid_plus = self.uid_plus;
        let session = self.session()?;
        let one = uid.to_string();
        session
            .uid_store(&one, "+FLAGS.SILENT (\\Deleted)")
            .map_err(told)?;
        // Only this Mail, as `move_to`: without UIDPLUS it stays marked,
        // and the inbox's search leaves it out.
        if uid_plus {
            session.uid_expunge(&one).map_err(told)?;
        }
        let _drained = session.take_all_unsolicited().count();
        Ok(())
    }

    fn close(&mut self) {
        if let Some(mut session) = self.session.take() {
            // Closing never fails the fetch.
            let _closed = session.logout();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn uids_go_out_as_runs() {
        assert_eq!(uid_set(&[1, 2, 3, 7, 9, 10]), "1:3,7,9:10");
        assert_eq!(uid_set(&[5]), "5");
        assert_eq!(uid_set(&[]), "");
    }
}
