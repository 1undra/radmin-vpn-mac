//! Chat messages relayed by the service on the attachment connection.
//! The layouts follow the Windows client: observed for received messages, read
//! from its own encoder for requests.
use crate::protocol::{display_text, field, int32, int64, optional, records, tlv, u32v, u64v, Record, CLIENT_OP};
use anyhow::{anyhow, ensure, Result};

/// Requests from the client and events from the service.
pub const OPERATION: u32 = 48;
pub const REPLY: u32 = 47;
/// Request and answer about members' names.
pub const NAMES: u32 = 49;
const NAMES_LIMIT: usize = 50;
/// Longest message the service announces, in UTF-16 units.
pub const TEXT_LIMIT: usize = 4000;
/// Identifiers hold milliseconds since 2022-01-01 above 22 lower bits.
const EPOCH_MS: u64 = 1_640_995_200_000;
/// Entry kinds; the last ones report membership changes.
const TEXT: u32 = 0;
const CREATED: u32 = 1;
const RESTRICTED: u32 = 3;
const UNRESTRICTED: u32 = 4;
const JOINED: u32 = 138;
const LEFT: u32 = 139;
/// State bit.
const DELETED: u32 = 1;

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Change {
    Posted { text: String, reply_to: Option<u64> },
    Edited { text: String, reply_to: Option<u64>, time_ms: u64 },
    Deleted,
    Created,
    /// With a target, the sender added or removed that member.
    Joined { target: Option<u64> },
    Left { target: Option<u64> },
    /// An administrator stops a member from writing, or allows it again.
    Restriction { target: u64, lifted: bool },
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ChatMessage {
    pub chat: u64,
    pub id: u64,
    pub sender: u64,
    pub change: Change,
}
impl ChatMessage {
    pub fn time_ms(&self) -> u64 {
        EPOCH_MS + (self.id >> 22)
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ChatCommand {
    /// Start, or find again, the private chat with a member.
    Open { member: u64 },
    Send { chat: u64, text: String, reply_to: Option<u64> },
    Edit { chat: u64, message: u64, text: String },
    Delete { chat: u64, message: u64 },
    Restrict { chat: u64, member: u64, lifted: bool },
    /// Older messages than `message`, or the ones around it. 0 stands for the end of the chat.
    History { chat: u64, message: u64, around: bool },
}
fn text_field(text: &str) -> Result<Vec<u8>> {
    ensure!(!text.trim().is_empty(), "chat message is empty");
    ensure!(text.encode_utf16().count() <= TEXT_LIMIT, "chat message too long");
    ensure!(!text.contains('\0'), "chat message contains a null character");
    Ok(tlv(0x0e000386, &[text.as_bytes(), &[0]].concat()))
}
impl ChatCommand {
    pub fn request(&self, id: u64) -> Result<Vec<u8>> {
        let chat = |id: &u64| u64v(0x02000381, *id);
        let message = |id: &u64| u64v(0x02000383, *id);
        let member = |id: &u64| u64v(0x020001e1, *id);
        let (kind, fields) = match self {
            Self::Open { member: m } => (0, member(m)),
            Self::Send { chat: c, text, reply_to } => (2, [
                chat(c),
                // Local number of the message; the service requires a non-zero one.
                u32v(0x01000384, (id as u32).max(1)),
                reply_to.as_ref().map(message).unwrap_or_default(),
                text_field(text)?,
            ].concat()),
            Self::Edit { chat: c, message: m, text } => (3, [chat(c), message(m), text_field(text)?].concat()),
            Self::Delete { chat: c, message: m } => (4, [chat(c), message(m)].concat()),
            Self::Restrict { chat: c, member: m, lifted } => (if *lifted { 6 } else { 5 }, [member(m), chat(c)].concat()),
            // As the Windows client: 0 reads backwards, 2 on both sides.
            Self::History { chat: c, message: m, around } => (9, [
                chat(c), message(m), u32v(0x01000397, if *around { 2 } else { 0 }), u32v(0x0b00039e, 1),
            ].concat()),
        };
        let command = [u32v(0x01000380, kind), fields].concat();
        let root = [u64v(0x02000340, id), u32v(0x0100034a, 1), tlv(0x1352, &command)].concat();
        Ok([u32v(CLIENT_OP, OPERATION), tlv(0x1348, &root)].concat())
    }
    /// The service confirms a change to its author without repeating it.
    pub fn change(&self, own: u64, reply: &Reply) -> Option<ChatMessage> {
        let (chat, id, change) = match self {
            Self::Send { chat, text, reply_to } => (*chat, reply.message?, Change::Posted { text: text.clone(), reply_to: *reply_to }),
            Self::Edit { chat, message, text } => (*chat, *message, Change::Edited { text: text.clone(), reply_to: None, time_ms: reply.time_ms? }),
            Self::Delete { chat, message } => (*chat, *message, Change::Deleted),
            Self::Open { .. } | Self::Restrict { .. } | Self::History { .. } => return None,
        };
        Some(ChatMessage { chat, id, sender: own, change })
    }
}
#[derive(Debug, Default, PartialEq, Eq)]
pub struct Reply {
    pub id: u64,
    pub status: u32,
    pub chat: Option<u64>,
    pub message: Option<u64>,
    pub time_ms: Option<u64>,
    pub entries: Vec<ChatMessage>,
    pub names: Vec<(u64, String)>,
}
impl Reply {
    pub fn read(data: &[u8]) -> Result<Self> {
        let fields = records(data)?;
        let f = records(field(&fields, 0x1349)?)?;
        let mut reply = Self {
            id: int64(field(&f, 0x02000340)?)?,
            status: int32(field(&f, 0x010001d2)?)?,
            ..Self::default()
        };
        if let Some(body) = optional(&f, 0x1351)? {
            let body = records(body)?;
            let first = |tag| body.iter().find(|r| r.tag == tag).map(|r| int64(r.value)).transpose();
            reply.chat = first(0x02000381)?;
            reply.message = first(0x02000383)?;
            reply.time_ms = first(0x04000389)?.map(file_time);
            // One unreadable message must not hide the others.
            reply.entries = body.iter().filter(|r| r.tag == 0x1346).filter_map(|r| entry(r.value).ok()?).collect();
            reply.names = member_names(&body);
        }
        Ok(reply)
    }
}
/// Windows file time: 100 ns units since 1601.
fn file_time(time: u64) -> u64 {
    (time / 10_000).saturating_sub(11_644_473_600_000)
}

/// Messages of one record; typing entries are skipped.
pub fn messages(data: &[u8]) -> Result<Vec<ChatMessage>> {
    let fields = records(data)?;
    let Some(root) = optional(&fields, 0x134c)? else {
        return Ok(vec![]);
    };
    let mut messages = vec![];
    for r in records(root)?.iter().filter(|r| r.tag == 0x1346) {
        messages.extend(entry(r.value)?);
    }
    Ok(messages)
}
fn entry(data: &[u8]) -> Result<Option<ChatMessage>> {
    let f = records(data)?;
    let kind = int32(field(&f, 0x01000382)?)?;
    // A reply repeats the tag: its own ID, then the ID it answers.
    let mut ids = f.iter().filter(|r| r.tag == 0x02000383).map(|r| int64(r.value));
    let id = ids.next().ok_or_else(|| anyhow!("chat message without ID"))??;
    let reply_to = ids.next().transpose()?;
    let state = optional(&f, 0x01000387)?.map(int32).transpose()?.unwrap_or(0);
    // An action names its author, then the member concerned.
    let mut members = f.iter().filter(|r| r.tag == 0x020001e1).map(|r| int64(r.value));
    let sender = members.next().ok_or_else(|| anyhow!("chat message without sender"))??;
    let target = members.next().transpose()?;
    let change = match kind {
        _ if state & DELETED != 0 => Change::Deleted,
        CREATED => Change::Created,
        JOINED => Change::Joined { target },
        LEFT => Change::Left { target },
        RESTRICTED | UNRESTRICTED => Change::Restriction {
            target: target.ok_or_else(|| anyhow!("restriction without member"))?,
            lifted: kind == UNRESTRICTED,
        },
        TEXT => {
            let Some(text) = optional(&f, 0x0e000386)? else {
                return Ok(None);
            };
            let text = std::str::from_utf8(text.strip_suffix(&[0]).unwrap_or(text))?;
            ensure!(text.len() <= 65536, "chat message too long");
            let text = text
                .chars()
                .filter(|c| !c.is_control() || matches!(c, '\n' | '\t'))
                .collect();
            if let Some(time) = optional(&f, 0x04000389)? {
                Change::Edited { text, reply_to, time_ms: file_time(int64(time)?) }
            } else {
                Change::Posted { text, reply_to }
            }
        }
        _ => return Ok(None),
    };
    Ok(Some(ChatMessage { chat: int64(field(&f, 0x02000381)?)?, id, sender, change }))
}

/// Asks the names of members, who may have left every shared network.
pub fn names_request(id: u64, members: &[u64]) -> Vec<u8> {
    let members: Vec<_> = members.iter().take(NAMES_LIMIT).map(|m| u64v(0x020001e1, *m)).collect();
    let root = [u64v(0x02000340, id), u64v(0x0200030f, id), members.concat()].concat();
    [u32v(CLIENT_OP, NAMES), tlv(0x1358, &root)].concat()
}
pub fn names(data: &[u8]) -> Result<Vec<(u64, String)>> {
    let fields = records(data)?;
    Ok(member_names(&records(field(&fields, 0x1359)?)?))
}
/// Unreadable members are skipped.
fn member_names(entries: &[Record]) -> Vec<(u64, String)> {
    let read = |value| -> Result<_> {
        let f = records(value)?;
        Ok((int64(field(&f, 0x020001e1)?)?, display_text(field(&f, 0x03000304)?)?))
    };
    entries.iter().filter(|r| r.tag == 0x1317).filter_map(|r| read(r.value).ok()).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::protocol::SERVER_OP;

    const ID: u64 = 0x092d_3932_7340_000f;
    fn entry(kind: u32, fields: &[Vec<u8>]) -> Vec<u8> {
        let start = [
            u64v(0x02000381, 0x0923_4489_0cc0_000f),
            u32v(0x01000382, kind),
            u64v(0x02000383, ID),
        ];
        tlv(0x1346, &[start.concat(), fields.concat()].concat())
    }
    fn record(entries: &[Vec<u8>]) -> Vec<u8> {
        let root = [u32v(0x010003a6, 7), entries.concat()].concat();
        [u32v(SERVER_OP, OPERATION), tlv(0x134c, &root)].concat()
    }
    /// Shapes recorded from Windows clients, with other identities.
    #[test]
    fn reads_posts_replies_edits_and_deletions() {
        let (sender, posted, time) = (u64v(0x020001e1, 42), u32v(0x01000387, 2), u64v(0x04000389, 0x01dd_987d_03f5_fe90));
        let text = |s: &str| tlv(0x0e000386, &[s.as_bytes(), &[0]].concat());
        let found = messages(&record(&[
            entry(0, &[sender.clone(), posted.clone(), text("été\u{1b}\nfin")]),
            entry(0, &[u64v(0x02000383, 5), sender.clone(), posted.clone(), text("😶")]),
            entry(0, &[sender.clone(), text("corrigé"), time.clone()]),
            entry(0, &[u64v(0x02000383, 5), sender.clone(), u32v(0x01000387, 1), time]),
            entry(3, &[sender.clone(), u64v(0x020001e1, 43), posted.clone()]),
            entry(1, &[sender.clone()]),
            entry(138, &[sender.clone()]),
            entry(139, &[sender.clone(), u64v(0x020001e1, 43)]),
            entry(0, &[sender.clone(), u32v(0x01000387, 3)]),
            tlv(0x134b, &[u64v(0x02000381, 1), sender.clone()].concat()),
        ]))
        .unwrap();
        let changes: Vec<_> = found.iter().map(|m| m.change.clone()).collect();
        assert_eq!(
            changes,
            [
                Change::Posted { text: "été\nfin".into(), reply_to: None },
                Change::Posted { text: "😶".into(), reply_to: Some(5) },
                Change::Edited { text: "corrigé".into(), reply_to: None, time_ms: 1_798_649_059_577 },
                Change::Deleted,
                Change::Restriction { target: 43, lifted: false },
                Change::Created,
                Change::Joined { target: None },
                Change::Left { target: Some(43) },
                Change::Deleted,
            ]
        );
        assert!(found.iter().all(|m| m.sender == 42 && m.id == ID));
        // Received at 1798648916462 by a real client.
        assert_eq!(found[0].time_ms(), 1_798_648_916_462 - 1_057);
        assert!(messages(&record(&[entry(0, &[sender, posted, tlv(0x0e000386, &[0xff, 0])])])).is_err());
        assert!(messages(&u32v(SERVER_OP, OPERATION)).unwrap().is_empty());
    }

    /// Field order of the Windows client's encoder.
    #[test]
    fn requests_follow_the_windows_encoding() {
        let send = ChatCommand::Send { chat: 9, text: "é".into(), reply_to: Some(5) };
        let body = [
            u32v(0x01000380, 2), u64v(0x02000381, 9), u32v(0x01000384, 7), u64v(0x02000383, 5),
            tlv(0x0e000386, "é\0".as_bytes()),
        ].concat();
        let root = [u64v(0x02000340, 7), u32v(0x0100034a, 1), tlv(0x1352, &body)].concat();
        assert_eq!(send.request(7).unwrap(), [u32v(CLIENT_OP, 48), tlv(0x1348, &root)].concat());
        for text in ["", " \n", "a\0b", &"é".repeat(TEXT_LIMIT + 1)] {
            assert!(ChatCommand::Send { chat: 9, text: text.into(), reply_to: None }.request(7).is_err());
        }
    }
    #[test]
    fn a_confirmed_message_carries_the_number_given_by_the_service() {
        let body = [u32v(0x01000380, 2), u64v(0x02000381, 9), u64v(0x02000383, ID), u64v(0x04000389, 0x01dd_987d_03f5_fe90)].concat();
        let root = [u64v(0x02000340, 7), u32v(0x0100034a, 1), u32v(0x010001d2, 0), tlv(0x1351, &body)].concat();
        let reply = Reply::read(&[u32v(SERVER_OP, REPLY), tlv(0x1349, &root)].concat()).unwrap();
        assert_eq!(reply, Reply { id: 7, status: 0, chat: Some(9), message: Some(ID), time_ms: Some(1_798_649_059_577), ..Reply::default() });
        let sent = ChatCommand::Send { chat: 9, text: "a".into(), reply_to: None }.change(42, &reply).unwrap();
        assert_eq!((sent.id, sent.sender), (ID, 42));
        let refused = [u64v(0x02000340, 7), u32v(0x010001d2, 3)].concat();
        assert_eq!(Reply::read(&tlv(0x1349, &refused)).unwrap().status, 3);
    }
    #[test]
    fn history_and_names_are_read_despite_a_broken_entry() {
        let request = ChatCommand::History { chat: 9, message: 5, around: false }.request(7).unwrap();
        let body = [u32v(0x01000380, 9), u64v(0x02000381, 9), u64v(0x02000383, 5), u32v(0x01000397, 0), u32v(0x0b00039e, 1)].concat();
        let root = [u64v(0x02000340, 7), u32v(0x0100034a, 1), tlv(0x1352, &body)].concat();
        assert_eq!(request, [u32v(CLIENT_OP, 48), tlv(0x1348, &root)].concat());
        let member = tlv(0x1317, &[u64v(0x020001e1, 42), crate::protocol::textv(0x03000304, "PC").unwrap()].concat());
        let good = entry(0, &[u64v(0x020001e1, 42), tlv(0x0e000386, b"a\0")]);
        let bad = entry(0, &[u64v(0x020001e1, 42), tlv(0x0e000386, &[0xff, 0])]);
        let body = [u32v(0x01000380, 9), u64v(0x02000381, 9), bad, good, member.clone(), tlv(0x1317, &[])].concat();
        let root = [u64v(0x02000340, 7), u32v(0x010001d2, 0), tlv(0x1351, &body)].concat();
        let reply = Reply::read(&tlv(0x1349, &root)).unwrap();
        assert_eq!((reply.entries.len(), reply.names), (1, vec![(42, "PC".into())]));
        assert_eq!(names(&tlv(0x1359, &[u64v(0x02000340, 1), member].concat())).unwrap().len(), 1);
    }
}
