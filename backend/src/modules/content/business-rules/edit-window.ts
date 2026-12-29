import { ConflictException } from '@nestjs/common';

// The database refuses late edits; turn that into a clear answer.
export function editWindow(error: unknown): never {
  if ((error as { constraint?: unknown } | null)?.constraint === 'edit_window') {
    throw new ConflictException({ code: 'edit_window_passed', message: 'You can only edit for 15 minutes.' });
  }
  throw error;
}
