import { Op } from '../core/Op';

/**
 * contact.sendRequest
 *   input  : { userId: string; reason?: string }
 *   output : { requestId: string }
 */
export interface SendRequestInput {
  userId: string;
  reason?: string;
}
export interface SendRequestOutput {
  requestId: string;
}
export const contactSendRequest = new Op<SendRequestInput, SendRequestOutput>('contact.sendRequest');
