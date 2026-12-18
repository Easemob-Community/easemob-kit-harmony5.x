import { Intent } from '../core/Intent';

/**
 * groupMember.tap
 *   payload: { groupId: string; userId: string }
 */
export interface GroupMemberTapPayload {
  groupId: string;
  userId: string;
}
export const groupMemberTap = new Intent<GroupMemberTapPayload>('groupMember.tap');
