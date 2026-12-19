/**
 * ContactAddData — typed data bag for the contact.add flow.
 *
 * Pages access this via:
 *   const session = emKit.sessions.get(sessionId);
 *   const data = session.data as ContactAddData;
 *
 * Draft retention: RequestComposePage writes data.reason on every onChange;
 * back carries NO data (the value is already in data.reason).
 */
export class ContactAddData {
  groupId: string = '';
  userId: string = '';
  reason: string = '';
}
