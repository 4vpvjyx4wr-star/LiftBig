import type { TemplateExercise, TemplateFolder, WorkoutTemplate } from '@/types/workout'

function row(n: number, reps: string, weight: string) {
  return Array.from({ length: n }, () => ({ targetReps: reps, targetWeight: weight }))
}

type TeOpts = {
  libraryId?: string
  isCardio?: boolean
  isCore?: boolean
  targetDuration?: string
  targetTimeSeconds?: string
  preferredSwapLibraryIds?: string[]
  targetRestSeconds?: number
}

function te(
  planId: string,
  slug: string,
  name: string,
  sets: number,
  reps: string,
  weight: string,
  opts: TeOpts = {},
): TemplateExercise {
  return {
    id: `${planId}__${slug}`,
    name,
    libraryId: opts.libraryId,
    isCardio: opts.isCardio,
    isCore: opts.isCore,
    targetDuration: opts.targetDuration,
    targetTimeSeconds: opts.targetTimeSeconds,
    preferredSwapLibraryIds: opts.preferredSwapLibraryIds,
    targetRestSeconds: opts.targetRestSeconds,
    sets: row(sets, reps, weight),
  }
}

function supersetPair(
  planId: string,
  label: string,
  a: {
    slug: string
    name: string
    sets: number
    reps: string
    weight: string
    opts?: TeOpts
  },
  b: {
    slug: string
    name: string
    sets: number
    reps: string
    weight: string
    opts?: TeOpts
  },
  restSeconds?: number,
): TemplateExercise[] {
  const groupId = `${planId}__ss-${label.toLowerCase()}`
  const restOpts = restSeconds != null ? { targetRestSeconds: restSeconds } : {}
  return [
    {
      ...te(planId, a.slug, a.name, a.sets, a.reps, a.weight, { ...a.opts, ...restOpts }),
      supersetGroupId: groupId,
      supersetLabel: label,
      supersetOrder: 1,
    },
    {
      ...te(planId, b.slug, b.name, b.sets, b.reps, b.weight, { ...b.opts, ...restOpts }),
      supersetGroupId: groupId,
      supersetLabel: label,
      supersetOrder: 2,
    },
  ]
}

export const JTC27_1_FOLDER: TemplateFolder = {
  id: 'folder-jtc27-1',
  name: 'JTC27-1',
  purpose:
    'Five lifting days with a fixed rest day between Legs and Upper B (ideally Thursday). Order: Push A → Pull A → Legs + Abs → Rest → Upper B → Delts/Arms/Core → optional weak-point session. Double progression across a 3-week block, then deload. Practical notes live on the folder and Day 1; day cards keep session-specific cues only.',
}

function planId(day: string): string {
  return `plan-jtc27-1-${day}`
}

const W = '' // leave loads blank so every user dials them in

const REST_120 = 120
const REST_90 = 90
const REST_60 = 60
const REST_45 = 45

const SUPERSET_HINT =
  'Supersets: rest after finishing both exercises in the pair, not between them. If the first exercise hurts the second (e.g. grip on leg raises), rest 20–30 s between them. Timers are set to the listed post-round rest.'

const SWAP_HINT =
  'Moves with an “or” backup: press Swap and pick the pinned alternative at the top of the similar list.'

const PRACTICAL_NOTES = [
  'Practical notes (program-wide)',
  'Warm-ups: 1–2 ramp-up sets on the first compound of the day, plus a set or two of light shoulder work (band pull-aparts, external rotations) before pressing. On Day 5, do a light warm-up set of the Smith press.',
  'Failure: keep heavy compounds (squat, DB/barbell RDL, incline press) 1+ reps shy of failure. Take isolations (laterals, curls, flyes, pushdowns) to or near failure in Week 3.',
  'Time-saving: if a session runs long, drop the last set of an isolation rather than shortening rest on compounds. On Day 3, the calf/ab pair is the first cut—keep just the ab wheel or plank if needed.',
  'Lateral delts: hit on Days 1, 4, and 5. Day 5 is the biggest lateral day (two lateral exercises). If shoulders feel beat up or progress stalls, trim one set from Day 5 cable laterals first.',
  'Biceps: trained on Days 2, 4, and 5. If elbows get cranky, drop to 2 sets on Day 5’s Bayesian curl.',
  '',
  '3-week progression (double progression)',
  'Week 1 — 2–3 RIR: dial in loads and technique; leave a little in the tank.',
  'Week 2 — 1–2 RIR: add reps or weight vs Week 1 on every lift.',
  'Week 3 — 0–1 RIR on isolations, 1 RIR on heavy compounds: beat Week 2 (peak week).',
  'After Week 3, deload (~half the sets, same or slightly lighter loads) before the next block. If numbers stall or joints ache earlier, deload sooner.',
  'Once every set hits the top of the rep range, increase the load next session.',
].join('\n')

const WEEK_ORDER =
  'Week order: 1 Push A → 2 Pull A → 3 Legs + Abs → 4 Rest (ideally Thursday) → 5 Upper B → 6 Delts/Arms/Core → optional weak-point. Missed a day? Do the next session in order; don’t double up.'

export const JTC27_1_PLANS: WorkoutTemplate[] = [
  {
    id: planId('push-a'),
    name: '1: Push A — Upper Chest + Delts',
    folderId: JTC27_1_FOLDER.id,
    notes: [
      WEEK_ORDER,
      SUPERSET_HINT,
      SWAP_HINT,
      '',
      'Incline DB press ~30°. Backup: incline barbell press.',
      'SS A (60 s): low-to-high cable fly + cable lateral raise.',
      'Dips: lean forward for chest bias.',
      '',
      PRACTICAL_NOTES,
    ].join('\n'),
    exercises: [
      te(planId('push-a'), 'incline-db', 'Incline DB Press (30°)', 3, '6–10', W, {
        libraryId: 'incline-dumbbell-press',
        preferredSwapLibraryIds: ['incline-bench-press'],
        targetRestSeconds: REST_120,
      }),
      te(planId('push-a'), 'seated-ohp', 'Seated DB Shoulder Press', 3, '8–12', W, {
        libraryId: 'seated-dumbbell-shoulder-press',
        targetRestSeconds: REST_90,
      }),
      ...supersetPair(
        planId('push-a'),
        'A',
        {
          slug: 'low-high-fly',
          name: 'Low-to-High Cable Fly',
          sets: 3,
          reps: '10–15',
          weight: W,
          opts: { libraryId: 'low-to-high-cable-fly' },
        },
        {
          slug: 'cable-lat',
          name: 'Cable Lateral Raise',
          sets: 3,
          reps: '12–20',
          weight: W,
          opts: { libraryId: 'cable-lateral-raise' },
        },
        REST_60,
      ),
      te(planId('push-a'), 'dips', 'Dips (lean forward)', 3, '8–12', W, {
        libraryId: 'chest-dip',
        preferredSwapLibraryIds: ['assisted-dip'],
        targetRestSeconds: REST_90,
      }),
      te(planId('push-a'), 'oh-tri', 'Overhead Cable Triceps Extension', 3, '10–15', W, {
        libraryId: 'overhead-cable-tricep-extension',
        targetRestSeconds: REST_60,
      }),
    ],
  },
  {
    id: planId('pull-a'),
    name: '2: Pull A — Lat Width',
    folderId: JTC27_1_FOLDER.id,
    notes: [
      WEEK_ORDER,
      SUPERSET_HINT,
      SWAP_HINT,
      '',
      'Pull-ups: wide pronated; add weight when you hit 10 reps.',
      'Row: chest-supported preferred; cable row is the swap.',
      'Lat pulldown: single-arm or neutral-grip.',
      'SS A (60 s): straight-arm pulldown + hanging leg raise.',
      'SS B (60 s): reverse pec deck / rear-delt fly + hammer curl.',
      'Grip: hanging leg raises right after heavy pulling can fry your grip—use straps, or swap to captain’s chair raises.',
    ].join('\n'),
    exercises: [
      te(planId('pull-a'), 'pullups', 'Pull-Ups (wide pronated)', 4, '6–10', W, {
        libraryId: 'pull-up',
        preferredSwapLibraryIds: ['assisted-pull-up', 'lat-pulldown'],
        targetRestSeconds: REST_120,
      }),
      te(planId('pull-a'), 'row', 'Chest-Supported Row', 3, '8–12', W, {
        libraryId: 'chest-supported-row',
        preferredSwapLibraryIds: ['seated-cable-row'],
        targetRestSeconds: REST_90,
      }),
      te(planId('pull-a'), 'lat-pd', 'Single-Arm Lat Pulldown', 3, '10–12', W, {
        libraryId: 'single-arm-lat-pulldown',
        preferredSwapLibraryIds: ['neutral-grip-lat-pulldown'],
        targetRestSeconds: REST_90,
      }),
      ...supersetPair(
        planId('pull-a'),
        'A',
        {
          slug: 'sap',
          name: 'Straight-Arm Pulldown',
          sets: 3,
          reps: '12–15',
          weight: W,
          opts: { libraryId: 'lat-prayer-stretch-cable' },
        },
        {
          slug: 'hlr',
          name: 'Hanging Leg Raise',
          sets: 3,
          reps: '8–15',
          weight: W,
          opts: {
            libraryId: 'leg-raise',
            isCore: true,
            preferredSwapLibraryIds: ['captains-chair-leg-raise', 'hanging-knee-raise'],
          },
        },
        REST_60,
      ),
      ...supersetPair(
        planId('pull-a'),
        'B',
        {
          slug: 'rev-pec',
          name: 'Reverse Pec Deck / Rear-Delt Fly',
          sets: 3,
          reps: '15–20',
          weight: W,
          opts: {
            libraryId: 'reverse-fly-machine',
            preferredSwapLibraryIds: ['rear-delt-fly', 'rear-delt-cable-fly'],
          },
        },
        {
          slug: 'hammer',
          name: 'Hammer Curl',
          sets: 3,
          reps: '10–12',
          weight: W,
          opts: { libraryId: 'hammer-curl' },
        },
        REST_60,
      ),
      te(planId('pull-a'), 'pronated-preacher', 'Pronated-Grip Preacher Curl', 3, '10–12', W, {
        libraryId: 'reverse-grip-preacher-curl',
        preferredSwapLibraryIds: ['preacher-curl'],
        targetRestSeconds: REST_60,
      }),
    ],
  },
  {
    id: planId('legs'),
    name: '3: Legs + Abs',
    folderId: JTC27_1_FOLDER.id,
    notes: [
      WEEK_ORDER,
      SUPERSET_HINT,
      SWAP_HINT,
      '',
      'Squat: barbell preferred; hack squat or leg press if fatigued.',
      'RDL: dumbbell preferred; barbell RDL is the backup.',
      'SS A (60–90 s): leg extension + lying/seated leg curl.',
      'SS B (60 s): standing or seated calf raise (full stretch, pause at bottom) + ab wheel or plank. Calves optional if short on time—cut this pair first.',
    ].join('\n'),
    exercises: [
      te(planId('legs'), 'squat', 'Barbell Squat', 3, '6–10', W, {
        libraryId: 'squat',
        preferredSwapLibraryIds: ['hack-squat', 'leg-press'],
        targetRestSeconds: REST_120,
      }),
      te(planId('legs'), 'db-rdl', 'Dumbbell Romanian Deadlift', 3, '8–10', W, {
        libraryId: 'dumbbell-romanian-deadlift',
        preferredSwapLibraryIds: ['romanian-deadlift'],
        targetRestSeconds: REST_120,
      }),
      ...supersetPair(
        planId('legs'),
        'A',
        {
          slug: 'leg-ext',
          name: 'Leg Extension',
          sets: 3,
          reps: '10–15',
          weight: W,
          opts: { libraryId: 'leg-extension' },
        },
        {
          slug: 'leg-curl',
          name: 'Lying / Seated Leg Curl',
          sets: 3,
          reps: '10–15',
          weight: W,
          opts: {
            libraryId: 'hamstring-curl',
            preferredSwapLibraryIds: ['seated-leg-curl'],
          },
        },
        REST_60,
      ),
      ...supersetPair(
        planId('legs'),
        'B',
        {
          slug: 'calf',
          name: 'Standing or Seated Calf Raise',
          sets: 3,
          reps: '10–15',
          weight: W,
          opts: {
            libraryId: 'standing-calf-raise',
            preferredSwapLibraryIds: ['seated-calf-raise', 'calf-raise'],
          },
        },
        {
          slug: 'ab-wheel',
          name: 'Ab Wheel or Plank',
          sets: 3,
          reps: '8–12',
          weight: W,
          opts: {
            libraryId: 'ab-wheel-rollout',
            isCore: true,
            preferredSwapLibraryIds: ['plank'],
            targetTimeSeconds: '45',
          },
        },
        REST_60,
      ),
      te(planId('legs'), 'cable-crunch', 'Cable Crunch', 3, '10–15', W, {
        libraryId: 'cable-crunch',
        isCore: true,
        targetRestSeconds: REST_60,
      }),
    ],
  },
  {
    id: planId('rest'),
    name: '4: Rest (ideally Thursday)',
    folderId: JTC27_1_FOLDER.id,
    notes:
      'Fixed rest day between Legs and Upper B. Ideally Thursday. No lifting—sleep, easy walk, eat, recover for Upper B.',
    exercises: [],
  },
  {
    id: planId('upper-b'),
    name: '5: Upper B — Back / Chest / Delts Volume',
    folderId: JTC27_1_FOLDER.id,
    notes: [
      WEEK_ORDER,
      SUPERSET_HINT,
      SWAP_HINT,
      '',
      'Lat pulldown: use a different grip than Day 2 (underhand or V-grip / neutral).',
      'Press: low-incline DB or machine incline.',
      'SS A (60 s): leaning DB lateral raise (4×12–20) + face pull (3×15–20).',
      'SS B (60 s): pushdown + cable curl (preacher curl backup).',
    ].join('\n'),
    exercises: [
      te(planId('upper-b'), 'lat-pd', 'Lat Pulldown (underhand / V-grip)', 3, '8–12', W, {
        libraryId: 'lat-pulldown',
        preferredSwapLibraryIds: ['neutral-grip-lat-pulldown'],
        targetRestSeconds: REST_90,
      }),
      te(planId('upper-b'), 'incline', 'Low-Incline DB Press', 3, '8–12', W, {
        libraryId: 'incline-dumbbell-press',
        preferredSwapLibraryIds: ['incline-machine-press'],
        targetRestSeconds: REST_120,
      }),
      te(planId('upper-b'), 'wide-row', 'Seated Cable Row (wide grip)', 3, '10–12', W, {
        libraryId: 'seated-cable-row',
        targetRestSeconds: REST_90,
      }),
      ...supersetPair(
        planId('upper-b'),
        'A',
        {
          slug: 'lean-lat',
          name: 'Leaning DB Lateral Raise',
          sets: 4,
          reps: '12–20',
          weight: W,
          opts: { libraryId: 'leaning-dumbbell-lateral-raise' },
        },
        {
          slug: 'face-pull',
          name: 'Face Pull',
          sets: 3,
          reps: '15–20',
          weight: W,
          opts: { libraryId: 'face-pull' },
        },
        REST_60,
      ),
      ...supersetPair(
        planId('upper-b'),
        'B',
        {
          slug: 'pushdown',
          name: 'Tricep Pushdown',
          sets: 3,
          reps: '10–15',
          weight: W,
          opts: { libraryId: 'tricep-pushdown' },
        },
        {
          slug: 'cable-curl',
          name: 'Cable Curl',
          sets: 3,
          reps: '10–15',
          weight: W,
          opts: {
            libraryId: 'cable-curl',
            preferredSwapLibraryIds: ['preacher-curl'],
          },
        },
        REST_60,
      ),
    ],
  },
  {
    id: planId('delts-arms'),
    name: '6: Delts, Arms + Core',
    folderId: JTC27_1_FOLDER.id,
    notes: [
      WEEK_ORDER,
      SUPERSET_HINT,
      SWAP_HINT,
      '',
      'Biggest lateral-delt day (Smith OHP + DB laterals, then rear-delt fly + cable laterals). Light warm-up set on the Smith press.',
      'SS A (90 s): Smith overhead press + DB lateral raise.',
      'SS B (60 s): rear-delt fly + cable lateral raise.',
      'SS C (60 s): skull crusher / JM press + Bayesian cable curl.',
      'If elbows get cranky, drop Bayesian curls to 2 sets. If shoulders feel beat, trim one set of cable laterals first.',
    ].join('\n'),
    exercises: [
      ...supersetPair(
        planId('delts-arms'),
        'A',
        {
          slug: 'smith-ohp',
          name: 'Smith Overhead Press',
          sets: 3,
          reps: '8–12',
          weight: W,
          opts: { libraryId: 'smith-machine-overhead-press' },
        },
        {
          slug: 'db-lat',
          name: 'DB Lateral Raise',
          sets: 3,
          reps: '12–20',
          weight: W,
          opts: { libraryId: 'lateral-raise' },
        },
        REST_90,
      ),
      ...supersetPair(
        planId('delts-arms'),
        'B',
        {
          slug: 'rear-delt',
          name: 'Rear-Delt Fly',
          sets: 3,
          reps: '15–20',
          weight: W,
          opts: {
            libraryId: 'rear-delt-fly',
            preferredSwapLibraryIds: ['rear-delt-cable-fly', 'reverse-fly-machine'],
          },
        },
        {
          slug: 'cable-lat',
          name: 'Cable Lateral Raise',
          sets: 3,
          reps: '12–20',
          weight: W,
          opts: { libraryId: 'cable-lateral-raise' },
        },
        REST_60,
      ),
      te(planId('delts-arms'), 'pec-deck', 'Pec Deck / DB Fly', 2, '12–15', W, {
        libraryId: 'machine-fly',
        preferredSwapLibraryIds: ['cable-fly', 'incline-dumbbell-fly'],
        targetRestSeconds: REST_60,
      }),
      ...supersetPair(
        planId('delts-arms'),
        'C',
        {
          slug: 'skull-jm',
          name: 'Skullcrusher / JM Press',
          sets: 3,
          reps: '10–12',
          weight: W,
          opts: {
            libraryId: 'skull-crusher',
            preferredSwapLibraryIds: ['jm-press'],
          },
        },
        {
          slug: 'bayesian',
          name: 'Bayesian Cable Curl',
          sets: 3,
          reps: '10–12',
          weight: W,
          opts: {
            libraryId: 'bayesian-cable-curl',
            preferredSwapLibraryIds: ['incline-cable-curl', 'cable-curl'],
          },
        },
        REST_60,
      ),
      te(planId('delts-arms'), 'pallof', 'Pallof Press', 3, '10–12/side', W, {
        libraryId: 'pallof-press',
        isCore: true,
        targetRestSeconds: REST_45,
      }),
      te(planId('delts-arms'), 'decline-sit', 'Decline Sit-Up or Reverse Crunch', 3, '10–15', W, {
        libraryId: 'weighted-decline-situp',
        isCore: true,
        preferredSwapLibraryIds: ['reverse-crunch', 'decline-reverse-crunch'],
        targetRestSeconds: REST_45,
      }),
    ],
  },
  {
    id: planId('optional-chest'),
    name: 'Optional: Upper-Chest / Delt Weak Point (~30–40 min)',
    folderId: JTC27_1_FOLDER.id,
    notes: [
      WEEK_ORDER,
      '',
      'OPTIONAL — pick your weakest point. This card is upper-chest / delt emphasis. Use the Lat/Back optional card instead if that is the weak link.',
      'Keep effort controlled; this is extra volume, not a sixth hard day every week.',
    ].join('\n'),
    exercises: [
      te(planId('optional-chest'), 'incline', 'Incline DB Press', 3, '10', W, {
        libraryId: 'incline-dumbbell-press',
        targetRestSeconds: REST_90,
      }),
      te(planId('optional-chest'), 'lat', 'Lateral Raise', 3, '15–20', W, {
        libraryId: 'lateral-raise',
        targetRestSeconds: REST_60,
      }),
      te(planId('optional-chest'), 'fly', 'Cable Fly', 2, '15', W, {
        libraryId: 'cable-fly',
        preferredSwapLibraryIds: ['low-to-high-cable-fly'],
        targetRestSeconds: REST_60,
      }),
    ],
  },
  {
    id: planId('optional-back'),
    name: 'Optional: Lat / Back Weak Point (~30–40 min)',
    folderId: JTC27_1_FOLDER.id,
    notes: [
      WEEK_ORDER,
      '',
      'OPTIONAL — lat/back emphasis. Pull-ups are AMRAP-ish within quality reps; don’t grind ugly failure every set.',
    ].join('\n'),
    exercises: [
      te(planId('optional-back'), 'pullups', 'Pull-Ups (AMRAP-ish)', 3, 'AMRAP', W, {
        libraryId: 'pull-up',
        preferredSwapLibraryIds: ['assisted-pull-up', 'lat-pulldown'],
        targetRestSeconds: REST_120,
      }),
      te(planId('optional-back'), 'sap', 'Straight-Arm Pulldown', 3, '12', W, {
        libraryId: 'lat-prayer-stretch-cable',
        targetRestSeconds: REST_60,
      }),
      te(planId('optional-back'), 'face-pull', 'Face Pull', 3, '15', W, {
        libraryId: 'face-pull',
        targetRestSeconds: REST_60,
      }),
    ],
  },
]
