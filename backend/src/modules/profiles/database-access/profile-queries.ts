import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';

export interface OnboardingState {
  nickname: string | null;
  onboarded: boolean;
}

const STATE = `SELECT nickname, onboarded_at IS NOT NULL AS onboarded
                 FROM app.profile WHERE id = $1 AND deleted_at IS NULL`;

@Injectable()
export class ProfileQueries {
  // The nickname stays empty until onboarding finishes. Every column has a default.
  async createEmpty(client: PoolClient): Promise<string> {
    const result = await client.query<{ id: string }>(
      'INSERT INTO app.profile DEFAULT VALUES RETURNING id',
    );
    const id = result.rows[0]?.id;
    if (!id) {
      throw new Error('Profile insert returned no id');
    }
    return id;
  }

  async state(client: PoolClient, id: string): Promise<OnboardingState | null> {
    const result = await client.query<OnboardingState>(STATE, [id]);
    return result.rows[0] ?? null;
  }

  // Locks the row, so two "finish" requests cannot run at once.
  async lockState(client: PoolClient, id: string): Promise<OnboardingState | null> {
    const result = await client.query<OnboardingState>(`${STATE} FOR UPDATE`, [id]);
    return result.rows[0] ?? null;
  }

  // Only during onboarding. Later changes need the 7-day rule.
  async setFirstNickname(client: PoolClient, id: string, nickname: string): Promise<boolean> {
    const result = await client.query(
      `UPDATE app.profile SET nickname = $2, nickname_set_at = now()
        WHERE id = $1 AND onboarded_at IS NULL AND deleted_at IS NULL`,
      [id, nickname],
    );
    return result.rowCount === 1;
  }

  async finishOnboarding(client: PoolClient, id: string, topicIds: number[]): Promise<void> {
    await client.query('DELETE FROM app.user_topic WHERE profile_id = $1', [id]);
    await client.query(
      'INSERT INTO app.user_topic (profile_id, topic_id) SELECT $1, unnest($2::smallint[])',
      [id, topicIds],
    );
    await client.query('UPDATE app.profile SET onboarded_at = now() WHERE id = $1', [id]);
  }
}
