import { DurableObject } from 'cloudflare:workers';
import { handle, reserve } from './writer.mjs';
import { verifyMember } from './member.mjs';

// Only one counter is stored per Firebase user. No draft text is persisted.
export class DailyLimit extends DurableObject {
  async take() {
    return this.ctx.storage.transaction(async tx => {
      const result = reserve(await tx.get('counter'), Date.now());
      if (!result.ok) return result;
      await tx.put('counter', result.counter);
      return { ok:true, remaining:result.remaining };
    });
  }
}

export default {
  async fetch(request, env) {
    return handle(request, {
      member: token => verifyMember(token, env.FIREBASE_PROJECT_ID),
      take: uid => env.LIMITS.getByName(uid).take(),
      generate: (model, input) => env.AI.run(model, input)
    });
  }
};
