/**
 * Intent<P> — a named intent key.
 * Pages emit intents; handlers (default or host-bound) receive them.
 */
export class Intent<P> {
  readonly name: string;
  constructor(name: string) {
    this.name = name;
  }
}
