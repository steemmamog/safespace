import { ConflictException, ForbiddenException, Injectable } from '@nestjs/common';
import type { AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { Database, isUniqueViolation } from '../../platform/public-interface/index.js';
import { lockNicknames } from '../database-access/nickname-lock.js';
import { OwnProfileQueries, type OwnProfile } from '../database-access/own-profile-queries.js';
import { parseNickname } from './nickname.js';
import { parseProfileChanges } from './profile-input.js';

type Auth = NonNullable<AuthenticatedRequest['auth']>;

function profileIdOf(auth: Auth): string {
  if (!auth.account || auth.account.status !== 1) throw new ForbiddenException();
  return auth.account.profileId;
}

const notOnboarded = () =>
  new ForbiddenException({ code: 'onboarding_required', message: 'Finish signing up first.' });

@Injectable()
export class ProfileService {
  constructor(
    private readonly database: Database,
    private readonly queries: OwnProfileQueries,
  ) {}

  async me(auth: Auth): Promise<OwnProfile> {
    const id = profileIdOf(auth);
    const profile = await this.database.asPerson(id, (client) => this.queries.find(client, id));
    if (!profile) throw notOnboarded();
    return profile;
  }

  async update(auth: Auth, body: unknown): Promise<OwnProfile> {
    const id = profileIdOf(auth);
    await this.me(auth); // refuses anyone who has not finished signing up
    const changes = parseProfileChanges(body);
    await this.database.asPerson(id, (client) => this.queries.update(client, id, changes));
    return this.me(auth);
  }

  async changeNickname(auth: Auth, body: unknown): Promise<OwnProfile> {
    const id = profileIdOf(auth);
    const next = parseNickname(body);
    try {
      await this.database.asPerson(id, async (client) => {
        const current = await this.queries.lockNickname(client, id);
        if (!current) throw notOnboarded();
        if (current.nickname === next) return;
        if (current.nickname.toLowerCase() === next.toLowerCase()) {
          return this.queries.changeCapitals(client, id, next);
        }
        if (current.tooSoon) {
          throw new ConflictException({
            code: 'nickname_change_too_soon',
            message: 'You can change your nickname once every 7 days.',
          });
        }
        await lockNicknames(client, [current.nickname, next]);
        await this.queries.replaceNickname(client, id, current.nickname, next);
      });
    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new ConflictException({ code: 'nickname_taken', message: 'That nickname is taken.' });
      }
      throw error;
    }
    return this.me(auth);
  }
}
