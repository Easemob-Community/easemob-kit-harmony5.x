/**
 * Op<I, O> — a named, typed operation key.
 * kit.register / run / intercept / override / on all use Op as the key.
 */
export class Op<I, O> {
  readonly name: string;
  constructor(name: string) {
    this.name = name;
  }
}
