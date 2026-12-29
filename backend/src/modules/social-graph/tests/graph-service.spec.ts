import { GraphService } from '../business-rules/graph-service.js';

const ID = '11111111-1111-1111-1111-111111111111';
const auth = { clerkUserId: 'u', account: { profileId: '1', status: 1 } };

function setup(blocks: { blockedByMe?: boolean; blockedMe?: boolean } = {}, targetId = '2') {
  const calls: string[] = [];
  const database = { asPerson: async (_: string, work: (c: unknown) => unknown) => work({}) };
  const directory = {
    byId: async () => ({ id: '1' }),
    byPublicId: async () => ({ id: targetId, publicId: ID }),
  };
  const queries = {
    lockPair: async () => {},
    relationship: async () => ({ blockedByMe: false, blockedMe: false, ...blocks }),
    follow: async () => void calls.push('follow'),
    unblock: async () => void calls.push('unblock'),
  };
  return { service: new GraphService(database as never, directory as never, queries as never), calls };
}

describe('GraphService', () => {
  it('hides a blocked profile in both directions', async () => {
    await expect(setup({ blockedMe: true }).service.view(auth, ID)).rejects.toMatchObject({ status: 404 });
    await expect(setup({ blockedByMe: true }).service.view(auth, ID)).rejects.toMatchObject({ status: 404 });
  });

  it('refuses to follow across a block but lets you unblock', async () => {
    const { service, calls } = setup({ blockedByMe: true });
    await expect(service.act(auth, ID, 'follow')).rejects.toMatchObject({ status: 404 });
    await service.act(auth, ID, 'unblock');
    expect(calls).toEqual(['unblock']);
  });

  it('refuses actions on yourself and bad ids', async () => {
    await expect(setup({}, '1').service.act(auth, ID, 'follow')).rejects.toMatchObject({ status: 400 });
    await expect(setup().service.act(auth, 'nope', 'follow')).rejects.toMatchObject({ status: 404 });
  });
});
