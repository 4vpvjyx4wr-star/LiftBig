"""Adds the powerlifting, weight-loss, and body-part focus plans to the catalog.

Run from the flutter folder: python3 tool/add_goal_plans.py
Safe to run again: plans with the same ids are replaced.
"""

import json

PATH = 'assets/liftbig_catalog.json'

with open(PATH) as handle:
    catalog = json.load(handle)

lifts = {lift['id']: lift for lift in catalog['lifts']}


def ex(lib, sets, reps, weight='', rest=None, notes=None, group=None, circuit=False, hold=None, name=None):
    lift = lifts.get(lib) if lib else None
    if lib and lift is None:
        raise SystemExit(f'Unknown library id {lib}')
    rows = reps if isinstance(reps, list) else [reps] * sets
    item = {
        'name': name or lift['name'],
        'libraryId': lib,
        'isCardio': bool(lift and lift.get('isCardio')),
        'isCore': bool(lift and ('core' in lift['muscleGroups'] or lift.get('repBasedCore'))),
        'isCircuit': circuit,
        'targetDuration': None,
        'sets': [{'reps': '' if hold else r, 'weight': weight} for r in rows],
        'targetRestSeconds': rest,
        'preferredSwapLibraryIds': [],
    }
    if hold:
        item['holdSeconds'] = hold
    if notes:
        item['notes'] = notes
    if group:
        item['supersetGroupId'], item['supersetLabel'], item['supersetOrder'] = group
    return item


def workout(wid, name, folder, notes, exercises):
    return {'id': wid, 'name': name, 'folderId': folder, 'notes': notes, 'exercises': exercises}


plans = []


def plan(folder_id, folder_name, purpose, quiz, sessions):
    plans.append((folder_id, folder_name, purpose, quiz, sessions))


# Powerlifting: beginner
f = 'folder-catalog-pl-beginner-3d'
plan(f, 'Beginner Powerlifting (3d)',
     'Squat, bench, and deadlift three days a week with simple linear progression.',
     dict(id='catalog-pl-beginner-3d', title='Beginner Powerlifting (3d)',
          description='Learn the squat, bench press, and deadlift and add weight every week.',
          experienceLevels=['beginner', 'intermediate'], goals=['powerlifting', 'strength'],
          days=[3], duration=['standard'], equipment=['commercialGym', 'homeGym'],
          styles=['compound', 'minimalist', 'balanced'], difficulty='Beginner', estimatedMinutes=60,
          primaryMuscles=['Squat', 'Bench', 'Deadlift', 'Legs', 'Chest', 'Back'],
          progressionStyle='Linear progression', goalTag='Powerlifting base', category='beginner'),
     [
         workout('plan-catalog-pl-beg-a', 'Day 1: Squat Focus', f,
                 'Add 5 lb to the squat and 2.5-5 lb to the bench each week you finish every rep. Stop each set with 1-2 reps left (RPE 8).',
                 [ex('squat', 5, '5', rest=180, notes='RPE 7-8. Same weight for all five sets.'),
                  ex('bench-press', 3, '5', rest=150),
                  ex('barbell-row', 3, '8', rest=90),
                  ex('plank', 3, '', hold=45, rest=60)]),
         workout('plan-catalog-pl-beg-b', 'Day 2: Bench Focus', f,
                 'Pause every bench rep on the chest for a one count, like in competition.',
                 [ex('bench-press', 5, '5', rest=180, notes='Pause each rep on the chest.'),
                  ex('overhead-press', 3, '6', rest=120),
                  ex('romanian-deadlift', 3, '8', rest=120),
                  ex('lat-pulldown', 3, '10', rest=90),
                  ex('tricep-pushdown', 3, '12', rest=60)]),
         workout('plan-catalog-pl-beg-c', 'Day 3: Deadlift Focus', f,
                 'Reset each deadlift rep on the floor. Add 10 lb a week while form stays the same.',
                 [ex('deadlift', 3, '5', rest=180, notes='RPE 8. Reset on the floor each rep.'),
                  ex('front-squat', 3, '6', rest=150),
                  ex('flat-dumbbell-press', 3, '10', rest=90),
                  ex('pull-up', 3, '6-10', rest=90),
                  ex('hanging-knee-raise', 3, '12', rest=60)]),
     ])

# Powerlifting: intermediate
f = 'folder-catalog-pl-intermediate-4d'
plan(f, 'Intermediate Powerlifting (4d)',
     'Heavy top sets and back-off volume for squat, bench, and deadlift, run by RPE.',
     dict(id='catalog-pl-intermediate-4d', title='Intermediate Powerlifting (4d)',
          description='Top sets by RPE, then back-off work. Built to grow your total.',
          experienceLevels=['intermediate', 'experienced'], goals=['powerlifting', 'strength'],
          days=[4], duration=['standard', 'long'], equipment=['commercialGym', 'homeGym'],
          styles=['compound', 'balanced'], difficulty='Intermediate', estimatedMinutes=75,
          primaryMuscles=['Squat', 'Bench', 'Deadlift', 'Legs', 'Chest', 'Back'],
          progressionStyle='RPE top sets', goalTag='Powerlifting total', category='intermediate'),
     [
         workout('plan-catalog-pl-int-a', 'Day 1: Heavy Squat', f,
                 'Work up to the top set, then drop about 10% for back-offs. Add weight when the top set feels easier than its RPE.',
                 [ex('squat', 5, ['3', '5', '5', '5', '5'], rest=240,
                     notes='Top triple at RPE 8, then 4x5 at about 90% of it.'),
                  ex('leg-press', 3, '10', rest=120),
                  ex('hamstring-curl', 3, '10', rest=90),
                  ex('ab-wheel-rollout', 3, '10', rest=60)]),
         workout('plan-catalog-pl-int-b', 'Day 2: Heavy Bench', f,
                 'Pause every competition bench rep.',
                 [ex('bench-press', 5, ['3', '5', '5', '5', '5'], rest=240,
                     notes='Paused top triple at RPE 8, then 4x5 at about 90%.'),
                  ex(None, 3, '6', rest=150, name='Close-Grip Bench Press', notes='RPE 7.'),
                  ex('chest-supported-row', 4, '10', rest=90),
                  ex('face-pull', 3, '15', rest=60),
                  ex('skull-crusher', 3, '10', rest=60)]),
         workout('plan-catalog-pl-int-c', 'Day 3: Heavy Deadlift', f,
                 'Keep the deadlift top set crisp. Back-offs should move fast.',
                 [ex('deadlift', 4, ['3', '4', '4', '4'], rest=240,
                     notes='Top triple at RPE 8, then 3x4 at about 90%.'),
                  ex('front-squat', 3, '5', rest=150, notes='RPE 7.'),
                  ex('good-morning', 3, '8', rest=120),
                  ex('pendlay-row', 4, '6', rest=90),
                  ex('hanging-knee-raise', 3, '12', rest=60)]),
         workout('plan-catalog-pl-int-d', 'Day 4: Bench Volume', f,
                 'Lighter, faster bench work to build volume.',
                 [ex('bench-press', 4, '8', rest=150, notes='RPE 7. Touch and go.'),
                  ex('overhead-press', 3, '6', rest=120),
                  ex('chest-dip', 3, '8', rest=90),
                  ex('lat-pulldown', 3, '10', rest=90),
                  ex('hammer-curl', 3, '12', rest=60)]),
     ])

# The quiz already lists this experienced SBD plan; it now has real workouts.
f = 'folder-catalog-sbd-strength'
plan(f, 'SBD Strength (4d)',
     'An experienced squat, bench, and deadlift block with heavy singles and doubles.',
     None,
     [
         workout('plan-catalog-sbd-a', 'Day 1: Squat Heavy', f,
                 'Heavy single, then doubles. Leave one good rep in the tank.',
                 [ex('squat', 5, ['1', '2', '2', '2', '2'], rest=300,
                     notes='Single at RPE 8-9, then 4x2 at about 90%.'),
                  ex('zercher-squat', 3, '6', rest=150),
                  ex('nordic-hamstring-curl', 3, '6', rest=90),
                  ex('pallof-press', 3, '12', rest=60)]),
         workout('plan-catalog-sbd-b', 'Day 2: Bench Heavy', f,
                 'Pause every competition rep.',
                 [ex('bench-press', 5, ['1', '2', '2', '2', '2'], rest=300,
                     notes='Paused single at RPE 8-9, then 4x2 at about 90%.'),
                  ex('incline-dumbbell-press', 3, '8', rest=120),
                  ex('t-bar-row', 4, '8', rest=90),
                  ex('rear-delt-fly', 3, '15', rest=60),
                  ex('tricep-pushdown', 3, '12', rest=60)]),
         workout('plan-catalog-sbd-c', 'Day 3: Deadlift Heavy', f,
                 'Pull from a dead stop every rep.',
                 [ex('deadlift', 4, ['1', '3', '3', '3'], rest=300,
                     notes='Single at RPE 8-9, then 3x3 at about 88%.'),
                  ex('squat', 3, '5', rest=180, notes='RPE 6. Speed work.'),
                  ex('back-extension', 3, '12', rest=90),
                  ex('barbell-row', 3, '8', rest=90)]),
         workout('plan-catalog-sbd-d', 'Day 4: Bench Volume', f,
                 'Moderate weight, many quality reps.',
                 [ex('bench-press', 5, '5', rest=150, notes='RPE 7.'),
                  ex('overhead-press', 3, '5', rest=120),
                  ex('pull-up', 4, '6-8', rest=90),
                  ex('skull-crusher', 3, '10', rest=60),
                  ex('farmers-walk', 3, '', hold=40, rest=60)]),
     ])

# Weight loss: full body with conditioning
f = 'folder-catalog-fat-loss-fb-3d'
plan(f, 'Fat Loss Full Body + Conditioning (3d)',
     'Three full-body strength sessions, each finished with a short conditioning circuit.',
     dict(id='catalog-fat-loss-fb-3d', title='Fat Loss Full Body + Conditioning (3d)',
          description='Keep your muscle with full-body lifting, then burn extra with a 10-minute circuit.',
          experienceLevels=['beginner', 'intermediate'], goals=['weightLoss'],
          days=[3], duration=['quick', 'standard'], equipment=['commercialGym', 'homeGym', 'dumbbellsOnly'],
          styles=['balanced', 'supersets', 'athletic'], difficulty='Beginner', estimatedMinutes=50,
          primaryMuscles=['Full body', 'Legs', 'Glutes', 'Core'],
          progressionStyle='Double progression', goalTag='Fat loss', category='beginner'),
     [
         workout('plan-catalog-fl-fb-a', 'Day A: Squat + Push', f,
                 'Rest only 60-90 seconds between sets. Walk 8-10k steps on the days between.',
                 [ex('goblet-squat', 3, '10-12', rest=75),
                  ex('push-up', 3, '8-15', rest=75),
                  ex('dumbbell-row', 3, '10-12', rest=75),
                  ex('dumbbell-romanian-deadlift', 3, '10-12', rest=75),
                  ex('kettlebell-swing', 3, '15', circuit=True),
                  ex('mountain-climber', 3, '', hold=30, circuit=True),
                  ex('bodyweight-squat', 3, '15', circuit=True, rest=60,
                     notes='Circuit: move station to station, rest after the round.')]),
         workout('plan-catalog-fl-fb-b', 'Day B: Hinge + Pull', f,
                 'Keep the pace up. Finish with the circuit.',
                 [ex('romanian-deadlift', 3, '8-10', rest=90),
                  ex('lat-pulldown', 3, '10-12', rest=75),
                  ex('walking-lunge', 3, '10', rest=75, notes='Each leg.'),
                  ex('standing-dumbbell-shoulder-press', 3, '10-12', rest=75),
                  ex('jump-squat', 3, '12', circuit=True),
                  ex('plank-shoulder-tap', 3, '', hold=30, circuit=True),
                  ex('burpee', 3, '8', circuit=True, rest=60)]),
         workout('plan-catalog-fl-fb-c', 'Day C: Full Body Pump', f,
                 'Pairs keep your heart rate up. Finish with an incline walk.',
                 [ex('leg-press', 3, '12-15', group=('plan-catalog-fl-fb-c__ss-a', 'A', 1)),
                  ex('machine-chest-press', 3, '12-15', rest=75, group=('plan-catalog-fl-fb-c__ss-a', 'A', 2)),
                  ex('seated-cable-row', 3, '12-15', group=('plan-catalog-fl-fb-c__ss-b', 'B', 1)),
                  ex('glute-bridge', 3, '15', rest=75, group=('plan-catalog-fl-fb-c__ss-b', 'B', 2)),
                  ex('incline-treadmill-walk', 1, '', hold=900, notes='Brisk pace you can talk through.')]),
     ])

# Weight loss: upper/lower with metabolic finishers
f = 'folder-catalog-fat-loss-ul-4d'
plan(f, 'Metabolic Upper/Lower (4d)',
     'Upper and lower days built from supersets, each with a hard 8-minute finisher.',
     dict(id='catalog-fat-loss-ul-4d', title='Metabolic Upper/Lower (4d)',
          description='Supersets and finishers that burn more in the same hour while you hold onto strength.',
          experienceLevels=['intermediate', 'experienced'], goals=['weightLoss'],
          days=[4], duration=['standard'], equipment=['commercialGym'],
          styles=['supersets', 'balanced', 'athletic'], difficulty='Intermediate', estimatedMinutes=55,
          primaryMuscles=['Upper', 'Lower', 'Full body'],
          progressionStyle='Double progression', goalTag='Fat loss', category='intermediate'),
     [
         workout('plan-catalog-fl-ul-a', 'Upper A', f, 'Rest after each pair, not between the two lifts.',
                 [ex('bench-press', 4, '6-8', rest=120),
                  ex('lat-pulldown', 3, '10-12', group=('plan-catalog-fl-ul-a__ss-a', 'A', 1)),
                  ex('incline-dumbbell-press', 3, '10-12', rest=75, group=('plan-catalog-fl-ul-a__ss-a', 'A', 2)),
                  ex('cable-lateral-raise', 3, '15', group=('plan-catalog-fl-ul-a__ss-b', 'B', 1)),
                  ex('tricep-pushdown', 3, '12-15', rest=60, group=('plan-catalog-fl-ul-a__ss-b', 'B', 2)),
                  ex('rowing-machine', 1, '', hold=480, notes='Finisher: 30s hard, 30s easy.')]),
         workout('plan-catalog-fl-ul-b', 'Lower A', f, 'Heavy squat first, then fast pairs.',
                 [ex('squat', 4, '6-8', rest=150),
                  ex('romanian-deadlift', 3, '10', group=('plan-catalog-fl-ul-b__ss-a', 'A', 1)),
                  ex('walking-lunge', 3, '10', rest=90, group=('plan-catalog-fl-ul-b__ss-a', 'A', 2), notes='Each leg.'),
                  ex('leg-extension', 3, '15', group=('plan-catalog-fl-ul-b__ss-b', 'B', 1)),
                  ex('hamstring-curl', 3, '15', rest=60, group=('plan-catalog-fl-ul-b__ss-b', 'B', 2)),
                  ex('kettlebell-swing', 4, '20', circuit=True),
                  ex('mountain-climber', 4, '', hold=30, circuit=True, rest=45)]),
         workout('plan-catalog-fl-ul-c', 'Upper B', f, 'Pull-focused upper day.',
                 [ex('barbell-row', 4, '8', rest=120),
                  ex('standing-dumbbell-shoulder-press', 3, '10', group=('plan-catalog-fl-ul-c__ss-a', 'A', 1)),
                  ex('assisted-pull-up', 3, '8-10', rest=75, group=('plan-catalog-fl-ul-c__ss-a', 'A', 2)),
                  ex('cable-fly', 3, '15', group=('plan-catalog-fl-ul-c__ss-b', 'B', 1)),
                  ex('cable-curl', 3, '12-15', rest=60, group=('plan-catalog-fl-ul-c__ss-b', 'B', 2)),
                  ex('stairmaster', 1, '', hold=600, notes='Finisher: steady, hard pace.')]),
         workout('plan-catalog-fl-ul-d', 'Lower B', f, 'Glute and hamstring focus with a sprint finisher.',
                 [ex('hip-thrust', 4, '8-10', rest=120),
                  ex('bulgarian-split-squat', 3, '10', group=('plan-catalog-fl-ul-d__ss-a', 'A', 1), notes='Each leg.'),
                  ex('back-extension', 3, '12', rest=75, group=('plan-catalog-fl-ul-d__ss-a', 'A', 2)),
                  ex('cable-crunch', 3, '15', group=('plan-catalog-fl-ul-d__ss-b', 'B', 1)),
                  ex('calf-raise', 3, '15', rest=60, group=('plan-catalog-fl-ul-d__ss-b', 'B', 2)),
                  ex('indoor-cycling', 1, '', hold=480, notes='Finisher: 20s sprint, 40s easy.')]),
     ])

# Glute and lower body focus
f = 'folder-catalog-glute-focus-4d'
plan(f, 'Glute & Lower Body Focus (4d)',
     'Two glute-focused lower days and two balanced upper days.',
     dict(id='catalog-glute-focus-4d', title='Glute & Lower Body Focus (4d)',
          description='Extra glute and leg volume twice a week, with upper days to stay balanced.',
          experienceLevels=['beginner', 'intermediate', 'experienced'], goals=['size', 'weightLoss', 'liftBig'],
          days=[3, 4], duration=['standard'], equipment=['commercialGym', 'apartmentGym'],
          styles=['bodybuilding', 'aesthetic', 'machines', 'balanced'], difficulty='Intermediate', estimatedMinutes=60,
          primaryMuscles=['Glutes', 'Legs', 'Lower', 'Core'],
          progressionStyle='Double progression', goalTag='Glute focus', category='intermediate'),
     [
         workout('plan-catalog-glute-a', 'Lower A: Glute Strength', f, 'Squeeze and hold the top of every hip thrust.',
                 [ex('hip-thrust', 4, '8-10', rest=120, notes='Pause 1 second at the top.'),
                  ex('romanian-deadlift', 3, '8-10', rest=120),
                  ex('bulgarian-split-squat', 3, '10', rest=90, notes='Each leg. Lean slightly forward for glutes.'),
                  ex('hip-abductor-machine', 3, '15-20', rest=60),
                  ex('cable-crunch', 3, '15', rest=60)]),
         workout('plan-catalog-glute-b', 'Upper A', f, 'Balanced upper body.',
                 [ex('incline-dumbbell-press', 3, '8-12', rest=90),
                  ex('lat-pulldown', 3, '10-12', rest=90),
                  ex('seated-dumbbell-shoulder-press', 3, '10', rest=90),
                  ex('seated-cable-row', 3, '12', rest=75),
                  ex('cable-lateral-raise', 3, '15', rest=60)]),
         workout('plan-catalog-glute-c', 'Lower B: Glute Volume', f, 'Higher reps and short rests.',
                 [ex('leg-press', 4, '12-15', rest=90, notes='Feet high and wide on the platform.'),
                  ex('cable-pull-through', 3, '12-15', rest=75),
                  ex('walking-lunge', 3, '12', rest=75, notes='Each leg.'),
                  ex('glute-kickback', 3, '15', rest=60, notes='Each leg.'),
                  ex('hamstring-curl', 3, '12', rest=60),
                  ex('banded-clamshell', 2, '20', rest=45)]),
         workout('plan-catalog-glute-d', 'Upper B + Core', f, 'Upper pump and core.',
                 [ex('machine-chest-press', 3, '10-12', rest=90),
                  ex('chest-supported-row', 3, '10-12', rest=90),
                  ex('face-pull', 3, '15', rest=60),
                  ex('dumbbell-curl', 3, '12', group=('plan-catalog-glute-d__ss-a', 'A', 1)),
                  ex('tricep-pushdown', 3, '12', rest=60, group=('plan-catalog-glute-d__ss-a', 'A', 2)),
                  ex('hanging-knee-raise', 3, '12', rest=60)]),
     ])

# Upper body and arms focus
f = 'folder-catalog-upper-arms-focus-4d'
plan(f, 'Upper Body & Arms Focus (4d)',
     'Chest, back, shoulders, and arms twice a week, with one efficient leg day.',
     dict(id='catalog-upper-arms-focus-4d', title='Upper Body & Arms Focus (4d)',
          description='Extra chest, shoulder, and arm volume for a bigger upper body, plus one leg day.',
          experienceLevels=['intermediate', 'experienced'], goals=['size', 'liftBig'],
          days=[4, 5], duration=['standard', 'long'], equipment=['commercialGym'],
          styles=['bodybuilding', 'aesthetic', 'supersets'], difficulty='Intermediate', estimatedMinutes=65,
          primaryMuscles=['Chest', 'Back', 'Shoulders', 'Arms', 'Upper'],
          progressionStyle='Double progression', goalTag='Upper body focus', category='intermediate'),
     [
         workout('plan-catalog-upper-a', 'Chest & Shoulders', f, 'Press heavy first, then chase the pump.',
                 [ex('incline-dumbbell-press', 4, '6-10', rest=120),
                  ex('bench-press', 3, '8', rest=120),
                  ex('cable-fly', 3, '12-15', rest=75),
                  ex('cable-lateral-raise', 4, '12-15', group=('plan-catalog-upper-a__ss-a', 'A', 1)),
                  ex('rear-delt-cable-fly', 4, '15', rest=60, group=('plan-catalog-upper-a__ss-a', 'A', 2))]),
         workout('plan-catalog-upper-b', 'Back & Arms', f, 'Width and thickness, then arm supersets.',
                 [ex('pull-up', 4, '6-10', rest=120),
                  ex('chest-supported-row', 3, '8-12', rest=90),
                  ex('single-arm-lat-pulldown', 3, '12', rest=75, notes='Each side.'),
                  ex('incline-dumbbell-curl', 3, '10-12', group=('plan-catalog-upper-b__ss-a', 'A', 1)),
                  ex('overhead-cable-tricep-extension', 3, '10-12', rest=60, group=('plan-catalog-upper-b__ss-a', 'A', 2)),
                  ex('hammer-curl', 3, '12', group=('plan-catalog-upper-b__ss-b', 'B', 1)),
                  ex('tricep-pushdown', 3, '12-15', rest=60, group=('plan-catalog-upper-b__ss-b', 'B', 2))]),
         workout('plan-catalog-upper-c', 'Legs', f, 'One efficient leg day.',
                 [ex('squat', 4, '6-8', rest=150),
                  ex('romanian-deadlift', 3, '8-10', rest=120),
                  ex('leg-extension', 3, '12-15', rest=75),
                  ex('seated-leg-curl', 3, '12-15', rest=75),
                  ex('standing-calf-raise', 4, '12', rest=60)]),
         workout('plan-catalog-upper-d', 'Upper Pump & Arms', f, 'Lighter weights, more reps, short rests.',
                 [ex('machine-shoulder-press', 3, '10-12', rest=90),
                  ex('machine-chest-press', 3, '12', rest=75),
                  ex('seated-cable-row', 3, '12', rest=75),
                  ex('ez-bar-curl', 3, '10', group=('plan-catalog-upper-d__ss-a', 'A', 1)),
                  ex('skull-crusher', 3, '10', rest=60, group=('plan-catalog-upper-d__ss-a', 'A', 2)),
                  ex('cable-curl', 2, '15', group=('plan-catalog-upper-d__ss-b', 'B', 1)),
                  ex('machine-triceps-extension', 2, '15', rest=60, group=('plan-catalog-upper-d__ss-b', 'B', 2))]),
     ])

new_folder_ids = {p[0] for p in plans}
new_workout_ids = {w['id'] for p in plans for w in p[4]}
catalog['folders'] = [x for x in catalog['folders'] if x['id'] not in new_folder_ids]
catalog['workouts'] = [x for x in catalog['workouts'] if x['id'] not in new_workout_ids]
new_quiz_ids = {p[3]['id'] for p in plans if p[3]}
catalog['quiz'] = [x for x in catalog['quiz'] if x['id'] not in new_quiz_ids]

for folder_id, name, purpose, quiz, sessions in plans:
    catalog['folders'].append({'id': folder_id, 'name': name, 'purpose': purpose})
    catalog['workouts'].extend(sessions)
    if quiz:
        quiz['workoutIds'] = [w['id'] for w in sessions]
        catalog['quiz'].append(quiz)

for entry in catalog['quiz']:
    if entry['id'] == 'catalog-sbd-strength':
        entry['workoutIds'] = ['plan-catalog-sbd-a', 'plan-catalog-sbd-b', 'plan-catalog-sbd-c', 'plan-catalog-sbd-d']
        if 'powerlifting' not in entry['goals']:
            entry['goals'] = ['powerlifting'] + entry['goals']
        entry['primaryMuscles'] = ['Squat', 'Bench', 'Deadlift']

# Existing strength plans built around the big three also suit powerlifters.
for entry in catalog['quiz']:
    muscles = set(entry.get('primaryMuscles', []))
    if {'Squat', 'Bench', 'Deadlift'} <= muscles and 'powerlifting' not in entry['goals']:
        entry['goals'].append('powerlifting')

with open(PATH, 'w') as handle:
    json.dump(catalog, handle, ensure_ascii=False, separators=(',', ':'))

missing = [
    (entry['id'], wid)
    for entry in catalog['quiz']
    for wid in entry['workoutIds']
    if wid not in {w['id'] for w in catalog['workouts']}
]
print('plans added:', len(plans), 'quiz entries now:', len(catalog['quiz']))
print('quiz workout ids still missing:', missing)
