import { BadRequestException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import type { PoolClient } from 'pg';
import type { AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { Database } from '../../platform/public-interface/index.js';
import { ProfileDirectory, type PublicProfile } from '../../profiles/public-interface/index.js';
import { GraphQueries, type Relationship } from '../database-access/graph-queries.js';

type Auth = NonNullable<AuthenticatedRequest['auth']>;
export type Action = 'follow' | 'unfollow' | 'block' | 'unblock' | 'mute' | 'unmute';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function profileIdOf(auth: Auth): string {
  if (!auth.account || auth.account.status !== 1) throw new ForbiddenException();
  return auth.account.profileId;
}

const notOnboarded = () =>
  new ForbiddenException({ code: 'onboarding_required', message: 'Finish signing up first.' });

interface Context {
  client: PoolClient;
  me: string;
  target: PublicProfile;
  relationship: Relationship;
}

@Injectable()
export class GraphService {
  constructor(
    private readonly database: Database,
    private readonly directory: ProfileDirectory,
    private readonly queries: GraphQueries,
  ) {}

  view(auth: Auth, publicId: string) {
    return this.withTarget(auth, publicId, false, async ({ client, me, target, relationship }) => {
      // Blocked either way looks exactly like a profile that does not exist.
      if (relationship.blockedByMe || relationship.blockedMe) throw new NotFoundException();
      const { id, ...profile } = target;
      return {
        ...profile,
        ...(await this.queries.counts(client, id)),
        isYou: id === me,
        relationship: {
          following: relationship.following,
          followsYou: relationship.followsYou,
          muted: relationship.muted,
        },
      };
    });
  }

  async act(auth: Auth, publicId: string, action: Action): Promise<void> {
    await this.withTarget(auth, publicId, true, async ({ client, me, target, relationship }) => {
      if (target.id === me) {
        throw new BadRequestException({ code: 'cannot_target_self', message: "You can't do that to yourself." });
      }
      const { blockedByMe, blockedMe } = relationship;
      // Someone who blocked you stays invisible, unless you blocked them too.
      if (blockedMe && !blockedByMe) throw new NotFoundException();
      if (blockedByMe && (action === 'follow' || action === 'mute')) throw new NotFoundException();
      await this.queries[action](client, me, target.id);
    });
  }

  list(auth: Auth, kind: 'blocked' | 'muted') {
    const me = profileIdOf(auth);
    return this.database.asPerson(me, async (client) => {
      if (!(await this.directory.byId(client, me))) throw notOnboarded();
      const ids = await (kind === 'blocked'
        ? this.queries.blockedIds(client, me)
        : this.queries.mutedIds(client, me));
      const profiles = await this.directory.byIds(client, ids);
      return { profiles: profiles.map(({ publicId, nickname, avatarId }) => ({ publicId, nickname, avatarId })) };
    });
  }

  private withTarget<T>(auth: Auth, publicId: string, lock: boolean, work: (c: Context) => Promise<T>) {
    const me = profileIdOf(auth);
    return this.database.asPerson(me, async (client) => {
      if (!(await this.directory.byId(client, me))) throw notOnboarded();
      const target = UUID.test(publicId) ? await this.directory.byPublicId(client, publicId) : null;
      if (!target) throw new NotFoundException();
      if (lock) await this.queries.lockPair(client, me, target.id);
      const relationship = await this.queries.relationship(client, me, target.id);
      return work({ client, me, target, relationship });
    });
  }
}
