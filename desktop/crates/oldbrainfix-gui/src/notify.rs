//! Desktop notifications, as Catlog's desktop shows them: the system's
//! notification service through notify-rust outside tests, a recorder
//! inside. On Linux a notification offers its buttons (Done, Snooze,
//! Not today, and their choices in place, #269), shows again in place of
//! the one with the same key, and is closed once its Occurrence is Done
//! or skipped. A Windows toast offers the same buttons but is neither
//! replaced nor closed: notify-rust shows each one anew and closes none.
//! On macOS it offers no buttons: more than one would go under a menu
//! titled "Options" in English only. On every system a click on the
//! notification itself is heard as [`crate::alerts::OPEN`], and the
//! notification goes once clicked (obf-1039).

use std::sync::{Arc, Mutex};

use crate::alerts::{Notice, Notifier};

/// The sound an escalated notification asks for (the freedesktop sound
/// naming spec's alarm).
pub const ALARM_SOUND: &str = "alarm-clock-elapsed";

/// The platform notification service; what is tapped on a notification
/// goes to `taps`.
pub struct DesktopNotifier {
    taps: std::sync::mpsc::Sender<crate::alerts::Event>,
    /// The id the notification service gave each key's notification,
    /// and whether a thread still waits for its buttons. One shown again
    /// in place keeps its id, and its waiter hears the new one's buttons.
    #[cfg(all(unix, not(target_os = "macos")))]
    ids: std::collections::HashMap<String, (u32, Arc<std::sync::atomic::AtomicBool>)>,
}

impl DesktopNotifier {
    pub fn new(taps: std::sync::mpsc::Sender<crate::alerts::Event>) -> DesktopNotifier {
        DesktopNotifier {
            taps,
            #[cfg(all(unix, not(target_os = "macos")))]
            ids: std::collections::HashMap::new(),
        }
    }
}

#[cfg(all(unix, not(target_os = "macos")))]
impl Notifier for DesktopNotifier {
    fn show(&mut self, notice: &Notice) {
        use notify_rust::{Hint, Notification, Urgency};
        let mut n = Notification::new();
        n.summary(&notice.title)
            .body(&notice.body)
            .appname(oldbrainfix_core::APP_NAME)
            .icon(crate::ICON_NAME)
            .hint(Hint::DesktopEntry(oldbrainfix_core::APP_ID.into()));
        for (id, label) in &notice.actions {
            n.action(id, label);
        }
        if notice.urgent {
            n.urgency(Urgency::Critical).sound_name(ALARM_SOUND);
        }
        if notice.silent {
            n.hint(Hint::SuppressSound(true));
        }
        let held = self.ids.get(&notice.key).cloned();
        if let Some((id, _)) = &held {
            n.id(*id);
        }
        match n.show() {
            Ok(handle) => {
                use std::sync::atomic::{AtomicBool, Ordering};
                let id = handle.id();
                if let Some((held_id, waiting)) = &held
                    && *held_id == id
                    && waiting.load(Ordering::SeqCst)
                {
                    return;
                }
                let waiting = Arc::new(AtomicBool::new(true));
                self.ids.insert(notice.key.clone(), (id, waiting.clone()));
                let taps = self.taps.clone();
                let key = notice.key.clone();
                std::thread::spawn(move || {
                    let waiter = waiting.clone();
                    handle.wait_for_action(|action| {
                        // It hears no more after one: the choices shown
                        // in place for it need a waiter of their own.
                        waiter.store(false, Ordering::SeqCst);
                        if action != "__closed" {
                            let tap = crate::alerts::Tap {
                                key,
                                action: action.to_string(),
                                at: chrono::Utc::now(),
                            };
                            drop(taps.send(crate::alerts::Event::Tap(tap)));
                        }
                    });
                    waiter.store(false, Ordering::SeqCst);
                });
            }
            Err(e) => eprintln!("oldbrainfix: notification: {e}"),
        }
    }

    fn close(&mut self, key: &str) {
        let Some((id, _)) = self.ids.remove(key) else {
            return;
        };
        let closed = zbus::block_on(async {
            zbus::Connection::session()
                .await?
                .call_method(
                    Some("org.freedesktop.Notifications"),
                    "/org/freedesktop/Notifications",
                    Some("org.freedesktop.Notifications"),
                    "CloseNotification",
                    &(id,),
                )
                .await
        });
        if let Err(e) = closed {
            eprintln!("oldbrainfix: closing a notification: {e}");
        }
    }
}

#[cfg(windows)]
impl Notifier for DesktopNotifier {
    fn show(&mut self, notice: &Notice) {
        use notify_rust::NotificationResponse;
        let mut n = notify_rust::Notification::new();
        n.summary(&notice.title)
            .body(&notice.body)
            .appname(oldbrainfix_core::APP_NAME);
        for (id, label) in &notice.actions {
            n.action(id, label);
        }
        // Without a sound name a toast stays silent, as a `silent` notice
        // is to.
        if notice.urgent {
            n.sound_name("Default");
        }
        // The toast is shown here; its handle waits for a click or a
        // button.
        let handle = match n.show() {
            Ok(handle) => handle,
            Err(e) => {
                eprintln!("oldbrainfix: notification: {e}");
                return;
            }
        };
        let taps = self.taps.clone();
        let key = notice.key.clone();
        std::thread::spawn(move || {
            let waited = handle.wait_for_response(|response: &NotificationResponse| {
                // A click on the notification itself is Open.
                let action = match response {
                    NotificationResponse::Default => crate::alerts::OPEN.to_string(),
                    NotificationResponse::Action(id) => id.clone(),
                    _ => return,
                };
                let tap = crate::alerts::Tap {
                    key,
                    action,
                    at: chrono::Utc::now(),
                };
                drop(taps.send(crate::alerts::Event::Tap(tap)));
            });
            if let Err(e) = waited {
                eprintln!("oldbrainfix: notification: {e}");
            }
        });
    }

    fn close(&mut self, _key: &str) {}
}

/// On macOS through mac-notification-sys itself, not notify-rust: a
/// notification without buttons there was handed over without waiting,
/// so its click was never heard (obf-1039). Waiting for the click blocks
/// this notification's own thread until it is clicked or gone; the
/// answer comes from the main thread's run loop, which the window runs.
#[cfg(target_os = "macos")]
impl Notifier for DesktopNotifier {
    fn show(&mut self, notice: &Notice) {
        let title = notice.title.clone();
        let body = notice.body.clone();
        let urgent = notice.urgent;
        let taps = self.taps.clone();
        let key = notice.key.clone();
        std::thread::spawn(move || {
            // Unset, the library posts as Finder, and a click brings up
            // Finder instead of this app. The first call sets it; later
            // ones only answer that it is set already. One the system
            // does not know, as a binary run outside its .app, posts as
            // Terminal, where the click then goes: said once.
            use mac_notification_sys::error::{ApplicationError, Error};
            if let Err(Error::Application(ApplicationError::CouldNotSet(id))) =
                mac_notification_sys::set_application(oldbrainfix_core::APP_ID)
            {
                eprintln!("oldbrainfix: notifications post as Terminal: {id} is not installed");
            }
            let mut n = mac_notification_sys::Notification::new();
            n.title(&title)
                .message(&body)
                .asynchronous(false)
                .wait_for_click(true);
            // Without a sound name it stays silent, as a `silent` notice
            // is to.
            if urgent {
                n.sound("Default");
            }
            match n.send() {
                Ok(response) => {
                    let clicked =
                        matches!(response, mac_notification_sys::NotificationResponse::Click);
                    if let Some(tap) = clicked_tap(key, clicked, chrono::Utc::now()) {
                        drop(taps.send(crate::alerts::Event::Tap(tap)));
                    }
                }
                Err(e) => eprintln!("oldbrainfix: notification: {e}"),
            }
        });
    }

    fn close(&mut self, _key: &str) {}
}

/// What a macOS notification without buttons answered, as a tap: a
/// click on it is Open, as a click on the notification itself is on the
/// other systems; one gone unclicked is none.
#[cfg_attr(
    all(not(target_os = "macos"), not(test)),
    expect(
        dead_code,
        reason = "only macOS reports which notification was clicked"
    )
)]
fn clicked_tap(
    key: String,
    clicked: bool,
    at: chrono::DateTime<chrono::Utc>,
) -> Option<crate::alerts::Tap> {
    clicked.then(|| crate::alerts::Tap {
        key,
        action: crate::alerts::OPEN.to_string(),
        at,
    })
}

/// What a [`RecordingNotifier`] was asked to do.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Recorded {
    Shown(Notice),
    Closed(String),
}

/// Keeps what would have been shown and closed, readable from outside.
#[derive(Debug, Default, Clone)]
pub struct RecordingNotifier {
    pub record: Arc<Mutex<Vec<Recorded>>>,
}

impl RecordingNotifier {
    /// Everything recorded so far, taken out.
    pub fn take(&self) -> Vec<Recorded> {
        self.record
            .lock()
            .map(|mut r| std::mem::take(&mut *r))
            .unwrap_or_default()
    }
}

impl Notifier for RecordingNotifier {
    fn show(&mut self, notice: &Notice) {
        if let Ok(mut record) = self.record.lock() {
            record.push(Recorded::Shown(notice.clone()));
        }
    }

    fn close(&mut self, key: &str) {
        if let Ok(mut record) = self.record.lock() {
            record.push(Recorded::Closed(key.to_string()));
        }
    }
}

#[cfg(test)]
mod tests;
