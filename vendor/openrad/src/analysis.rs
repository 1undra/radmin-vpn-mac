//! Opt-in local capture of records this client does not understand, used to
//! study missing features such as chat. Off unless the frontend starts it.
//! Ordinary traffic is reduced to one line per new flow, without its content.
use crate::protocol::records;
use serde_json::{json, Value};
use std::{
    collections::HashSet,
    fs::File,
    io::Write,
    sync::{
        atomic::{AtomicBool, Ordering},
        Mutex,
    },
    time::{SystemTime, UNIX_EPOCH},
};

const FILE_BYTES: u64 = 4 * 1024 * 1024;
const VALUE_BYTES: usize = 2048;
const FLOWS: usize = 512;
/// Attachment operations the engine already handles.
const KNOWN: [u32; 9] = [6, 7, 11, 16, 17, 23, 29, 40, 45];
/// Login and membership operations, of which only the unknown entries are kept.
const MEMBERSHIP: [u32; 6] = [9, 21, 37, 38, 41, 42];
const MEMBERSHIP_ENTRIES: [u32; 8] = [
    0x1315, 0x1317, 0x1318, 0x131e, 0x1323, 0x131d, 0x132e, 0x1366,
];
const CHAT_ID: u32 = 0x0200_0381;

struct Capture {
    file: File,
    written: u64,
    flows: HashSet<(u64, u16, u8, u16)>,
}
static ACTIVE: AtomicBool = AtomicBool::new(false);
static CAPTURE: Mutex<Option<Capture>> = Mutex::new(None);

/// `file` must be opened for appending and private to the user.
pub fn start(file: File) -> std::io::Result<()> {
    let written = file.metadata()?.len();
    *CAPTURE.lock().unwrap_or_else(|e| e.into_inner()) = Some(Capture {
        file,
        written,
        flows: HashSet::new(),
    });
    ACTIVE.store(true, Ordering::Release);
    Ok(())
}
pub fn stop() {
    ACTIVE.store(false, Ordering::Release);
    *CAPTURE.lock().unwrap_or_else(|e| e.into_inner()) = None;
}
fn active() -> bool {
    ACTIVE.load(Ordering::Acquire)
}
fn write(capture: &mut Capture, kind: &str, details: Value) {
    let time = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_millis() as u64);
    let mut line = json!({"time_ms": time, "kind": kind, "details": details}).to_string();
    line.push('\n');
    if capture.written + line.len() as u64 > FILE_BYTES {
        return;
    }
    // Analysis must never disturb the connection, even with a full disk.
    if capture.file.write_all(line.as_bytes()).is_ok() {
        capture.written += line.len() as u64;
    }
}
fn record(kind: &str, details: impl FnOnce() -> Value) {
    if let Some(capture) = CAPTURE.lock().unwrap_or_else(|e| e.into_inner()).as_mut() {
        write(capture, kind, details());
    }
}
fn hex(data: &[u8]) -> String {
    data.iter()
        .take(VALUE_BYTES)
        .map(|b| format!("{b:02x}"))
        .collect()
}
/// Containers have no type byte; type 0x0a holds passwords and key material,
/// of which only the length is kept.
fn describe(data: &[u8], depth: usize) -> Value {
    let Ok(fields) = records(data) else {
        return json!({"bytes": data.len(), "hex": hex(data)});
    };
    fields
        .iter()
        .map(|f| {
            let mut value = json!({"tag": format!("0x{:08x}", f.tag), "bytes": f.value.len()});
            match f.tag >> 24 {
                0 if depth < 6 => value["fields"] = describe(f.value, depth + 1),
                0x0a => value["redacted"] = true.into(),
                _ => value["hex"] = hex(f.value).into(),
            }
            value
        })
        .collect()
}

/// Whether a record, at any depth, refers to a chat.
fn mentions_chat(data: &[u8], depth: usize) -> bool {
    records(data).is_ok_and(|fields| {
        fields.iter().any(|f| {
            f.tag == CHAT_ID || (f.tag >> 24 == 0 && depth < 6 && mentions_chat(f.value, depth + 1))
        })
    })
}
pub(crate) fn control(operation: u32, data: &[u8]) {
    if active() && MEMBERSHIP.contains(&operation) {
        let Ok(fields) = records(data) else { return };
        for root in fields.iter().filter(|f| f.tag >> 24 == 0) {
            let entries: Vec<_> = records(root.value)
                .unwrap_or_default()
                .into_iter()
                .filter(|e| {
                    e.tag >> 24 == 0
                        && (!MEMBERSHIP_ENTRIES.contains(&e.tag) || mentions_chat(e.value, 0))
                })
                .map(|e| json!({"tag": format!("0x{:08x}", e.tag), "bytes": e.value.len(), "fields": describe(e.value, 1)}))
                .collect();
            if !entries.is_empty() {
                record("membership", || json!({"operation": operation, "root": format!("0x{:08x}", root.tag), "entries": entries}));
            }
        }
    } else if active() && !KNOWN.contains(&operation) {
        record("control", || json!({"operation": operation, "bytes": data.len(), "fields": describe(data, 0)}));
    }
}
/// Decrypted record of an authenticated peer, before tunnel decoding.
pub(crate) fn tunnel(peer: u64, data: &[u8]) {
    if active() && data.len() >= 2 && ![0, 3, 7].contains(&u16::from_be_bytes([data[0], data[1]])) {
        record("tunnel", || json!({"peer": peer, "bytes": data.len(), "hex": hex(data)}));
    }
}
pub(crate) fn datagram(command: usize, channel: u8, payload: &[u8]) {
    if active() {
        record("udp_command", || json!({"command": command, "channel": channel, "bytes": payload.len(), "hex": hex(payload)}));
    }
}
/// First frame of each flow a peer opens: protocol and port only.
pub(crate) fn frame(peer: u64, frame: &[u8]) {
    if !active() || frame.len() < 14 {
        return;
    }
    let ethertype = u16::from_be_bytes([frame[12], frame[13]]);
    let (mut protocol, mut port) = (0, 0);
    if ethertype == 0x0800 {
        let ip = &frame[14..];
        if ip.len() < 20 {
            return;
        }
        protocol = ip[9];
        let header = usize::from(ip[0] & 15) * 4;
        if [6, 17].contains(&protocol) {
            let Some(ports) = ip.get(header..header + 4) else { return };
            // Replies to connections opened by this Mac are not interesting.
            if protocol == 6 && ip.get(header + 13).is_none_or(|flags| flags & 0x12 != 0x02) {
                return;
            }
            port = u16::from_be_bytes([ports[2], ports[3]]);
        }
    }
    let mut guard = CAPTURE.lock().unwrap_or_else(|e| e.into_inner());
    let Some(capture) = guard.as_mut() else { return };
    if capture.flows.len() < FLOWS && capture.flows.insert((peer, ethertype, protocol, port)) {
        write(capture, "flow", json!({"peer": peer, "ethertype": format!("0x{ethertype:04x}"),
            "protocol": protocol, "port": port, "broadcast": frame[0] & 1 != 0}));
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    use crate::protocol::{textv, tlv, u32v, SERVER_OP};
    use std::fs::OpenOptions;

    /// Other tests exchange traffic at the same time; only this peer counts here.
    const PEER: u64 = 987_654_321;

    #[test]
    fn captures_only_unknown_records_hides_secrets_and_packet_content() {
        let path = std::env::temp_dir().join(format!("openrad-analysis-{}", std::process::id()));
        let open = || OpenOptions::new().create(true).append(true).open(&path).unwrap();
        let chat = [
            u32v(SERVER_OP, 77),
            tlv(0x1400, &[textv(0x03000304, "bonjour").unwrap(), tlv(0x0a0001cd, b"secret")].concat()),
        ]
        .concat();
        let mut syn = vec![0u8; 54];
        syn[12] = 8;
        syn[14] = 0x45;
        syn[23] = 6;
        syn[36..38].copy_from_slice(&4899u16.to_be_bytes());
        syn[47] = 2;
        control(77, &chat);
        assert!(!path.exists(), "nothing is written while analysis is off");
        start(open()).unwrap();
        control(77, &chat);
        control(38, &[u32v(SERVER_OP, 38), tlv(0x1316, &tlv(0x1317, &u32v(0x01000305, 1)))].concat());
        tunnel(PEER, &[0, 3, 0, 0, 0, 1]);
        tunnel(PEER, &[0, 9, b'x']);
        frame(PEER, &syn);
        frame(PEER, &syn);
        syn[47] = 0x10;
        syn[37] = 1;
        frame(PEER, &syn);
        stop();
        control(77, &chat);
        let text = std::fs::read_to_string(&path).unwrap();
        std::fs::remove_file(&path).unwrap();
        let lines: Vec<Value> = text
            .lines()
            .map(|l| serde_json::from_str::<Value>(l).unwrap())
            .filter(|l| l["details"]["operation"] == 77 || l["details"]["peer"] == PEER)
            .collect();
        assert_eq!(lines.iter().map(|l| l["kind"].as_str().unwrap()).collect::<Vec<_>>(), ["control", "tunnel", "flow"]);
        let message = textv(0x03000304, "bonjour").unwrap();
        assert!(text.contains(&hex(&message[8..])), "message text is kept: {text}");
        assert!(!text.contains(&hex(b"secret")), "passwords are not");
        assert_eq!(lines[2]["details"]["port"], 4899);
    }
}
