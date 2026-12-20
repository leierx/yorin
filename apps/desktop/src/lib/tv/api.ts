import { commands } from '$lib/ipc/bindings';
import { isTauri } from '$lib/platform';

export type TvInvite = { host: string; malLoggedIn: boolean };
export type TvSendOptions = {
  library: boolean;
  trackers: boolean;
  addons: boolean;
  mediaSources: boolean;
  mangaSources: boolean;
};

/** Send to TV: a pasted code's text in, a sealed transfer out. Tokens never reach the webview (the core builds it). */
export interface TvApi {
  /** Reads the TV's code; rejects with the message to show when it isn't one. */
  invite(text: string): Promise<TvInvite>;
  send(text: string, options: TvSendOptions): Promise<void>;
}

const tauriTv: TvApi = {
  invite: (text) => commands.tvInvite(text) as unknown as Promise<TvInvite>,
  send: async (text, options) => void (await commands.tvSend(text, options)),
};

const wait = (ms: number) => new Promise((r) => setTimeout(r, ms));

/** Browser mock: any `yorin-transfer://` code works, and sending takes a moment. */
const mockTv: TvApi = {
  async invite(text) {
    await wait(120);
    const m = /^yorin-transfer:\/\/([^:/?]+):\d+\?/.exec(text.trim());
    if (!m) throw { kind: 'NotFound', message: "That isn't a Yorin TV code." };
    return { host: m[1]!, malLoggedIn: true };
  },
  async send() {
    await wait(1400);
  },
};

export const tvApi: TvApi = isTauri ? tauriTv : mockTv;
