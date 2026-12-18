/**
 * FakeSdk — stands in for the real Easemob SDK.
 * Records every sendFriendRequest call so tests can assert on it.
 */
export interface FriendRequestCall {
  userId: string;
  reason?: string;
}

export class FakeSdk {
  private _calls: FriendRequestCall[] = [];
  private _nextId: number = 1;

  sendFriendRequest(userId: string, reason?: string): string {
    const requestId = 'req-' + this._nextId.toString();
    this._nextId++;
    this._calls.push({ userId, reason });
    return requestId;
  }

  get calls(): FriendRequestCall[] {
    return this._calls.slice();
  }

  reset(): void {
    this._calls = [];
    this._nextId = 1;
  }
}

export const fakeSdk = new FakeSdk();
