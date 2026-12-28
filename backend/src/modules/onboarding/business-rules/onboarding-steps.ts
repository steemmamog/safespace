import { BadRequestException, ConflictException, ForbiddenException, Injectable } from '@nestjs/common';
import type { AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { isUniqueViolation, OrchestratorDatabase } from '../../platform/public-interface/index.js';
import { ProfileRegistration } from '../../profiles/public-interface/index.js';
import { TopicCatalog } from '../../topics/public-interface/index.js';
import { parseNickname, parseTopics } from './onboarding-input.js';

type Auth = NonNullable<AuthenticatedRequest['auth']>;
export type Step = 'birth_date' | 'nickname' | 'topics' | 'done';

function profileIdOf(auth: Auth): string {
  if (!auth.account || auth.account.status !== 1) {
    throw new ForbiddenException();
  }
  return auth.account.profileId;
}

@Injectable()
export class OnboardingSteps {
  constructor(
    private readonly database: OrchestratorDatabase,
    private readonly profiles: ProfileRegistration,
    private readonly topics: TopicCatalog,
  ) {}

  async status(auth: Auth): Promise<{ step: Step }> {
    if (!auth.account) return { step: 'birth_date' };
    const state = await this.profiles.state(profileIdOf(auth));
    if (state?.onboarded) return { step: 'done' };
    return { step: state?.nickname ? 'topics' : 'nickname' };
  }

  async setNickname(auth: Auth, body: unknown): Promise<{ nickname: string }> {
    const profileId = profileIdOf(auth);
    const nickname = parseNickname(body);
    let saved: boolean;
    try {
      saved = await this.profiles.setFirstNickname(profileId, nickname);
    } catch (error) {
      // Covers both a nickname in use and one held for its previous owner.
      if (isUniqueViolation(error)) {
        throw new ConflictException({ code: 'nickname_taken', message: 'That nickname is taken.' });
      }
      throw error;
    }
    if (!saved) {
      throw new ConflictException({
        code: 'already_onboarded',
        message: 'You have already finished signing up.',
      });
    }
    return { nickname };
  }

  async finish(auth: Auth, body: unknown): Promise<{ step: 'done' }> {
    const profileId = profileIdOf(auth);
    const slugs = parseTopics(body);
    await this.database.run(async (client) => {
      const state = await this.profiles.lockState(client, profileId);
      if (!state) throw new ForbiddenException();
      if (state.onboarded) return; // Calling this twice is harmless.
      if (!state.nickname) {
        throw new ConflictException({ code: 'nickname_required', message: 'Choose a nickname first.' });
      }
      const ids = await this.topics.activeIds(client, slugs);
      if (ids.length !== slugs.length) {
        throw new BadRequestException({ code: 'invalid_topics', message: 'One of those topics does not exist.' });
      }
      await this.profiles.finishOnboarding(client, profileId, ids);
    });
    return { step: 'done' };
  }
}
