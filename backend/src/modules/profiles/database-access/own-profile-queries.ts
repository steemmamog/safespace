import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';
import type { ProfileChanges } from '../business-rules/profile-input.js';

export interface OwnProfile {
  publicId: string;
  nickname: string;
  bio: string | null;
  avatarId: number;
  discoverable: boolean;
  nicknameChangeAllowedAt: Date;
}

// One change of nickname every 7 days; the old one is held for 30 days.
@Injectable()
export class OwnProfileQueries {
  async find(client: PoolClient, id: string): Promise<OwnProfile | null> {
    const result = await client.query<OwnProfile>(
      `SELECT public_id AS "publicId", nickname, bio, avatar_id AS "avatarId", discoverable,
              nickname_set_at + interval '7 days' AS "nicknameChangeAllowedAt"
         FROM app.profile
        WHERE id = $1 AND onboarded_at IS NOT NULL AND deleted_at IS NULL`,
      [id],
    );
    return result.rows[0] ?? null;
  }

  async lockNickname(client: PoolClient, id: string) {
    const result = await client.query<{ nickname: string; tooSoon: boolean }>(
      `SELECT nickname, nickname_set_at + interval '7 days' > now() AS "tooSoon"
         FROM app.profile
        WHERE id = $1 AND onboarded_at IS NOT NULL AND deleted_at IS NULL
          FOR UPDATE`,
      [id],
    );
    return result.rows[0] ?? null;
  }

  async changeCapitals(client: PoolClient, id: string, nickname: string): Promise<void> {
    await client.query('UPDATE app.profile SET nickname = $2 WHERE id = $1', [id, nickname]);
  }

  async replaceNickname(client: PoolClient, id: string, old: string, next: string): Promise<void> {
    await client.query(
      `INSERT INTO app.retired_nickname (nickname, profile_id, reserved_until)
       VALUES (lower($2), $1, now() + interval '30 days')
       ON CONFLICT (nickname) DO UPDATE
          SET profile_id = EXCLUDED.profile_id, reserved_until = EXCLUDED.reserved_until`,
      [id, old],
    );
    // Taking back your own old name ends its reservation.
    await client.query(
      'DELETE FROM app.retired_nickname WHERE nickname = lower($2) AND profile_id = $1',
      [id, next],
    );
    await client.query(
      'UPDATE app.profile SET nickname = $2, nickname_set_at = now() WHERE id = $1',
      [id, next],
    );
  }

  async update(client: PoolClient, id: string, changes: ProfileChanges): Promise<void> {
    await client.query(
      `UPDATE app.profile
          SET bio = CASE WHEN $2::boolean THEN $3::text ELSE bio END,
              avatar_id = COALESCE($4::smallint, avatar_id),
              avatar_changed_at = CASE WHEN $4::smallint <> avatar_id THEN now()
                                       ELSE avatar_changed_at END,
              discoverable = COALESCE($5::boolean, discoverable)
        WHERE id = $1`,
      [id, changes.bio !== undefined, changes.bio ?? null, changes.avatarId ?? null, changes.discoverable ?? null],
    );
  }
}
