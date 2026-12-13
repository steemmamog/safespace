import { createHmac } from 'node:crypto';
import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type { AppConfig } from '../../platform/public-interface/index.js';

// The database stores only these keyed hashes, never a Google or Clerk ID.
@Injectable()
export class IdentityHasher {
  private readonly key: Buffer;

  constructor(config: ConfigService<AppConfig, true>) {
    this.key = Buffer.from(config.get('IDENTITY_HASH_KEY', { infer: true }), 'base64');
  }

  hash(externalId: string): Buffer {
    return createHmac('sha256', this.key).update(externalId).digest();
  }
}
