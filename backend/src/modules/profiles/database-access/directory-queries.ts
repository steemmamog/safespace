import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';

export interface PublicProfile {
  id: string; // internal, never send it
  publicId: string;
  nickname: string;
  bio: string | null;
  avatarId: number;
}

const SELECT = `SELECT id, public_id AS "publicId", nickname, bio, avatar_id AS "avatarId"
                  FROM app.profile
                 WHERE onboarded_at IS NOT NULL AND deleted_at IS NULL`;

@Injectable()
export class DirectoryQueries {
  async byId(client: PoolClient, id: string): Promise<PublicProfile | null> {
    const result = await client.query<PublicProfile>(`${SELECT} AND id = $1`, [id]);
    return result.rows[0] ?? null;
  }

  async byPublicId(client: PoolClient, publicId: string): Promise<PublicProfile | null> {
    const result = await client.query<PublicProfile>(`${SELECT} AND public_id = $1`, [publicId]);
    return result.rows[0] ?? null;
  }

  async topicIds(client: PoolClient, id: string): Promise<number[]> {
    const result = await client.query<{ id: number }>(
      'SELECT topic_id AS id FROM app.user_topic WHERE profile_id = $1',
      [id],
    );
    return result.rows.map((row) => row.id);
  }

  async byIds(client: PoolClient, ids: string[]): Promise<PublicProfile[]> {
    const result = await client.query<PublicProfile>(
      `${SELECT} AND id = ANY($1::bigint[]) ORDER BY array_position($1::bigint[], id)`,
      [ids],
    );
    return result.rows;
  }
}
