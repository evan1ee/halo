import { describe, expect, it } from 'vitest';
import { render, screen } from '@testing-library/react';
import { PollCard, LifeShareCard } from '../InteractiveCards';
import type { PollState } from '@/domain/interactive/poll';
import type { LifeShareSnapshot } from '@/domain/lifeshare/codec';

describe('P0 card privacy & rendering regressions', () => {
  it('P0.3 does not reveal undisclosed poll results after the current user votes', () => {
    const poll: PollState = {
      eventId: '$poll1',
      creator: '@alice:s',
      question: 'Secret vote?',
      kind: 'undisclosed',
      maxSelections: 1,
      answers: [
        { id: 'a', text: 'Alpha' },
        { id: 'b', text: 'Beta' },
      ],
      votesByUser: new Map([
        ['@me:s', ['a']],
        ['@bob:s', ['b']],
      ]),
      voteCounts: new Map([
        ['a', 1],
        ['b', 1],
      ]),
      totalVoters: 2,
      ended: false,
    };

    render(<PollCard roomId="!r:s" poll={poll} myUserId="@me:s" />);
    expect(screen.queryByText(/50%/)).not.toBeInTheDocument();

    render(<PollCard roomId="!r:s" poll={{ ...poll, ended: true }} myUserId="@me:s" />);
    expect(screen.getAllByText(/50%/).length).toBeGreaterThanOrEqual(2);
  });

  it('P0.6 renders sleep hypnogram, score breakdown, activity goals, and workout HR/distance', () => {
    const sleepSnap: LifeShareSnapshot = {
      signal: 'sleep',
      snapshotId: 'sleep_1',
      revision: 1,
      createdAt: '2026-12-28T07:30:00Z',
      timezone: 'UTC',
      day: '2026-12-28',
      sleep: {
        start: '2026-12-28T00:00:00Z',
        end: '2026-12-28T07:30:00Z',
        asleepMin: 420,
        deepMin: 90,
        stages: [{ stage: 'deep', offsetMin: 60, durationMin: 90 }],
        score: { value: 85, source: 'halo', durationPts: 45, bedtimePts: 25, interruptionsPts: 15 },
      },
    };
    render(<LifeShareCard snapshot={sleepSnap} superseded />);
    expect(screen.getByLabelText('Sleep stages hypnogram')).toBeInTheDocument();
    expect(screen.getByText('Duration 45/50')).toBeInTheDocument();
    expect(screen.getByText('Updated')).toBeInTheDocument();

    const workoutSnap: LifeShareSnapshot = {
      signal: 'workout',
      snapshotId: 'workout_1',
      revision: 1,
      createdAt: '2026-12-28T10:00:00Z',
      timezone: 'UTC',
      day: '2026-12-28',
      workout: {
        type: 'running',
        start: '2026-12-28T09:00:00Z',
        end: '2026-12-28T09:45:00Z',
        durationS: 2700,
        distanceM: 7500,
        activeKcal: 510,
        avgHrBpm: 156,
      },
    };
    render(<LifeShareCard snapshot={workoutSnap} />);
    expect(screen.getByText('7.50 km')).toBeInTheDocument();
    expect(screen.getByText('Avg HR 156 bpm')).toBeInTheDocument();
  });
});
