import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';
import { Database } from '../../platform/public-interface/index.js';
import { lockNicknames } from '../database-access/nickname-lock.js';
import { ProfileQueries, type OnboardingState } from '../database-access/profile-queries.js';

// Methods that take a `client` run inside the caller's transaction.
@Injectable()
export class ProfileRegistration {
  constructor(
    private readonly queries: ProfileQueries,
    private readonly database: Database,
  ) {}

  createEmpty(client: PoolClient): Promise<string> {
    return this.queries.createEmpty(client);
  }

  state(profileId: string): Promise<OnboardingState | null> {
    return this.database.asPerson(profileId, (client) => this.queries.state(client, profileId));
  }

  setFirstNickname(profileId: string, nickname: string): Promise<boolean> {
    return this.database.asPerson(profileId, async (client) => {
      await lockNicknames(client, [nickname]);
      return this.queries.setFirstNickname(client, profileId, nickname);
    });
  }

  lockState(client: PoolClient, profileId: string): Promise<OnboardingState | null> {
    return this.queries.lockState(client, profileId);
  }

  finishOnboarding(client: PoolClient, profileId: string, topicIds: number[]): Promise<void> {
    return this.queries.finishOnboarding(client, profileId, topicIds);
  }
}
