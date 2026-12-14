/// How to do an exercise: what it works, how to set up, the steps, and what
/// to avoid.
class ExerciseGuide {
  final String muscles;
  final String setup;
  final List<String> steps;
  final List<String> mistakes;

  /// What to search for to watch it done.
  final String video;

  const ExerciseGuide({
    required this.muscles,
    required this.setup,
    required this.steps,
    required this.mistakes,
    required this.video,
  });

  Uri get videoUrl => Uri.https('www.youtube.com', '/results', {'search_query': '$video proper form'});
}

const _lateralRaise = ExerciseGuide(
  muscles: 'Side delts (the width of your shoulders)',
  setup: 'Stand tall with light dumbbells at your sides, palms facing in, a small bend in the elbows.',
  steps: [
    'Brace your core and lean forward very slightly.',
    'Raise the dumbbells out to the sides, leading with your elbows, not your hands.',
    'Stop at shoulder height. Your hands stay level with or just below your elbows.',
    'Pause for a second, then lower slowly over 3 seconds.',
  ],
  mistakes: [
    'Swinging the body to get the weight up. Go lighter.',
    'Shrugging, which moves the work to your traps.',
    'Lifting above shoulder height.',
  ],
  video: 'dumbbell lateral raise',
);

const _seatedRow = ExerciseGuide(
  muscles: 'Mid back (lats, rhomboids), rear delts, biceps',
  setup: 'Sit at the cable row with feet on the plates, knees slightly bent, chest up. Hold the handle with arms long.',
  steps: [
    'Sit tall and set your shoulders back and down.',
    'Pull the handle to your belly button, driving your elbows back close to your body.',
    'Squeeze your shoulder blades together for a second.',
    'Let the arms straighten slowly and feel the stretch in your back, without rounding.',
  ],
  mistakes: [
    'Leaning far back to move the weight.',
    'Rounding your lower back on the way forward.',
    'Shrugging the shoulders up to the ears.',
  ],
  video: 'seated cable row',
);

const _hamstringCurl = ExerciseGuide(
  muscles: 'Hamstrings (back of the thighs)',
  setup: 'Set the machine so the pad sits just above your heels and your knees line up with the pivot point.',
  steps: [
    'Hold the handles and press your hips into the pad.',
    'Curl your heels toward you in one smooth motion.',
    'Squeeze the hamstrings hard at the end for a second.',
    'Lower slowly over 3 seconds, stopping just before the weight stack touches.',
  ],
  mistakes: [
    'Hips lifting off the pad.',
    'Letting the weight drop on the way down.',
    'Using a weight so heavy you only move half the range.',
  ],
  video: 'hamstring curl machine',
);

const _legExtension = ExerciseGuide(
  muscles: 'Quads (front of the thighs)',
  setup: 'Sit with your back against the pad, knees lined up with the pivot point and the roller on your lower shins.',
  steps: [
    'Hold the handles and keep your hips down on the seat.',
    'Straighten your legs until your knees are fully extended.',
    'Squeeze your quads at the top for a second.',
    'Lower slowly over 3 seconds.',
  ],
  mistakes: ['Kicking the weight up with momentum.', 'Lifting your hips off the seat.', 'Dropping the weight fast.'],
  video: 'leg extension machine',
);

const _hackSquat = ExerciseGuide(
  muscles: 'Quads, glutes, adductors',
  setup:
      'Hack squat: back flat on the pad, shoulders under the pads, feet shoulder width in the middle of the platform. '
      'Barbell squat: bar on your upper back, feet shoulder width, toes turned out a little.',
  steps: [
    'Take a big breath and brace your stomach as if about to be punched.',
    'Bend at the hips and knees together, knees travelling in line with your toes.',
    'Go down until your thighs are at least parallel to the floor, staying in control.',
    'Push through your whole foot to stand back up, breathing out near the top.',
  ],
  mistakes: [
    'Knees caving inward.',
    'Heels lifting off the floor.',
    'Lower back rounding at the bottom.',
    'Bouncing out of the bottom.',
  ],
  video: 'hack squat',
);

const _latPulldown = ExerciseGuide(
  muscles: 'Lats (the width of your back), biceps, rear delts',
  setup: 'Set the thigh pad so your legs are locked in. Grip the bar a little wider than your shoulders.',
  steps: [
    'Sit tall, chest up, and lean back just slightly.',
    'Pull your elbows down toward your ribs, bringing the bar to your upper chest.',
    'Squeeze your lats at the bottom for a second.',
    'Let the bar rise slowly until your arms are straight and your lats stretch.',
  ],
  mistakes: [
    'Swinging your body back to pull the weight.',
    'Pulling the bar behind your neck.',
    'Pulling with the hands instead of driving the elbows.',
  ],
  video: 'lat pulldown',
);

const exerciseGuides = <String, ExerciseGuide>{
  'Incline DB Press': ExerciseGuide(
    muscles: 'Upper chest, front delts, triceps',
    setup: 'Set the bench to 30–45°. Sit with the dumbbells on your thighs, then kick them up as you lie back.',
    steps: [
      'Press the dumbbells up over your upper chest, palms facing forward.',
      'Pull your shoulder blades back and down into the bench.',
      'Lower slowly to the sides of your upper chest, elbows about 45° from your body.',
      'Press up and slightly in until the arms are straight, without banging the dumbbells together.',
    ],
    mistakes: [
      'Bench set too steep, which turns it into a shoulder press.',
      'Elbows flared straight out to the sides.',
      'Arching the lower back off the bench.',
    ],
    video: 'incline dumbbell press',
  ),
  'Chest Press Machine': ExerciseGuide(
    muscles: 'Chest, front delts, triceps',
    setup: 'Set the seat so the handles line up with the middle of your chest. Sit with your back flat on the pad.',
    steps: [
      'Grip the handles a little wider than shoulder width.',
      'Pull your shoulders back and keep your chest up.',
      'Press forward until your arms are almost straight, then squeeze your chest.',
      'Return slowly until you feel a stretch across your chest.',
    ],
    mistakes: [
      'Seat too high or too low, which moves the work to your shoulders.',
      'Shoulders rolling forward at the end of the press.',
      'Locking your elbows hard.',
    ],
    video: 'chest press machine',
  ),
  'Machine Shoulder Press': ExerciseGuide(
    muscles: 'Front and side delts, triceps',
    setup: 'Set the seat so the handles start at about chin height. Sit with your back firm against the pad.',
    steps: [
      'Brace your core and keep your feet flat.',
      'Press the handles up until your arms are almost straight.',
      'Lower with control back to chin height.',
      'Keep your head and back against the pad the whole time.',
    ],
    mistakes: ['Arching your back off the pad.', 'Locking out hard at the top.', 'Dropping the handles too low.'],
    video: 'machine shoulder press',
  ),
  'DB Lateral Raises': _lateralRaise,
  'Lateral Raises': _lateralRaise,
  'Cable Triceps Pushdown': ExerciseGuide(
    muscles: 'Triceps',
    setup: 'Attach a bar or rope to the high pulley. Stand close, with a slight forward lean.',
    steps: [
      'Pin your elbows to your sides.',
      'Push the handle down until your arms are fully straight.',
      'Pause and squeeze the triceps at the bottom.',
      'Let the handle rise slowly until your forearms are just above parallel to the floor.',
    ],
    mistakes: [
      'Elbows drifting forward and back.',
      'Leaning your body weight over the bar.',
      'Stopping short of full extension.',
    ],
    video: 'cable tricep pushdown',
  ),
  'Overhead Rope Extension': ExerciseGuide(
    muscles: 'Triceps, especially the long head',
    setup: 'Attach a rope to a low or mid pulley. Turn away, rope behind your head, one foot forward.',
    steps: [
      'Lean forward slightly, elbows pointing forward beside your head.',
      'Let your hands go back behind your head until your triceps stretch.',
      'Extend your arms straight up and forward, keeping your elbows still.',
      'Return slowly into the stretch.',
    ],
    mistakes: ['Elbows flaring wide.', 'Arching the back.', 'Moving the upper arms instead of the forearms.'],
    video: 'overhead cable tricep extension rope',
  ),
  'Lat Pulldown': _latPulldown,
  'Lat Pulldown (Neutral Grip)': ExerciseGuide(
    muscles: _lats,
    setup: 'Attach a close neutral-grip handle, with palms facing each other. Lock your legs under the pad.',
    steps: [
      'Sit tall, chest up, and lean back slightly.',
      'Pull the handle to your upper chest, driving your elbows down and slightly forward.',
      'Squeeze your back at the bottom for a second.',
      'Let your arms straighten slowly and feel the stretch.',
    ],
    mistakes: ['Swinging to move the weight.', 'Shoulders shrugging up at the top.', 'Cutting the stretch short.'],
    video: 'neutral grip lat pulldown',
  ),
  'Chest-Supported Row': ExerciseGuide(
    muscles: 'Mid back, lats, rear delts',
    setup: 'Lie face down on an incline bench (about 30°) or the row machine pad, with a dumbbell in each hand.',
    steps: [
      'Keep your chest on the pad the whole time.',
      'Row the weights toward your lower chest, elbows at about 45°.',
      'Squeeze your shoulder blades together at the top.',
      'Lower slowly until your arms are straight.',
    ],
    mistakes: ['Lifting your chest off the pad.', 'Shrugging instead of rowing.', 'Jerking the weight up.'],
    video: 'chest supported dumbbell row',
  ),
  'Seated Row': _seatedRow,
  'Rear Delt Fly': ExerciseGuide(
    muscles: 'Rear delts, upper back',
    setup:
        'On the pec deck, face the pad and set the handles to the rear-fly position. Or bend over with light dumbbells.',
    steps: [
      'Hold the handles with arms out in front and a soft bend in the elbows.',
      'Sweep your arms out and back in a wide arc.',
      'Stop when your arms are in line with your body, then pause.',
      'Return slowly to the front.',
    ],
    mistakes: [
      'Squeezing the shoulder blades hard, which moves work to the mid back.',
      'Shrugging.',
      'Going too heavy and bending the elbows a lot.',
    ],
    video: 'reverse pec deck rear delt fly',
  ),
  'Dumbbell Curls': ExerciseGuide(
    muscles: 'Biceps, forearms',
    setup: 'Stand tall with a dumbbell in each hand, arms straight, palms facing forward.',
    steps: [
      'Keep your elbows pinned by your sides.',
      'Curl the dumbbells up, turning your little finger up slightly at the top.',
      'Squeeze your biceps hard for a second.',
      'Lower slowly over 3 seconds until your arms are straight.',
    ],
    mistakes: [
      'Swinging the hips to get the weight up.',
      'Elbows coming forward at the top.',
      'Not straightening the arm at the bottom.',
    ],
    video: 'dumbbell bicep curl',
  ),
  'Incline DB Curls': ExerciseGuide(
    muscles: 'Biceps, especially the long head',
    setup: 'Set a bench to about 45–60°. Sit back with your arms hanging straight down behind your body.',
    steps: [
      'Keep your back and head on the bench.',
      'Curl the dumbbells up without moving your elbows forward.',
      'Squeeze at the top.',
      'Lower slowly into a full stretch.',
    ],
    mistakes: [
      'Lifting your shoulders off the bench.',
      'Using weights too heavy to control.',
      'Cutting the stretch short.',
    ],
    video: 'incline dumbbell curl',
  ),
  'Back Squat / Hack Squat': _hackSquat,
  'Front Squat / Hack Squat': ExerciseGuide(
    muscles: _hackSquatMuscles,
    setup:
        'Hack squat: as for the back squat version. Front squat: bar resting on the front of your shoulders, '
        'elbows high, feet shoulder width.',
    steps: [
      'Brace your core with a big breath.',
      'Squat down keeping your torso as upright as you can, knees moving forward over your toes.',
      'Go down until your thighs are at least parallel to the floor.',
      'Drive up through your whole foot, elbows staying high on the front squat.',
    ],
    mistakes: [
      'Elbows dropping on the front squat, which tips the bar forward.',
      'Knees caving inward.',
      'Heels lifting.',
    ],
    video: 'front squat',
  ),
  'Leg Press': ExerciseGuide(
    muscles: 'Quads, glutes, hamstrings',
    setup: 'Sit with your back and hips flat on the pad. Feet shoulder width in the middle of the platform.',
    steps: [
      'Unlock the safety handles and hold the side grips.',
      'Lower the platform until your knees reach about 90°.',
      'Push through your whole foot to press it back up.',
      'Stop just before your knees lock.',
    ],
    mistakes: [
      'Lowering so far that your hips curl up off the pad.',
      'Locking your knees at the top.',
      'Knees caving inward.',
    ],
    video: 'leg press',
  ),
  'Leg Extension': _legExtension,
  'Hamstring Curl': _hamstringCurl,
  'Calf Raise': ExerciseGuide(
    muscles: 'Calves',
    setup: 'Stand on a step or the calf machine with the balls of your feet on the edge, heels hanging off.',
    steps: [
      'Lower your heels as far as they go and hold the stretch for a second.',
      'Push up through your big toe as high as you can.',
      'Squeeze at the top for a second.',
      'Lower slowly over 3 seconds.',
    ],
    mistakes: ['Bouncing at the bottom.', 'Bending the knees to help.', 'Doing small half reps.'],
    video: 'standing calf raise',
  ),
  'Flat DB Press': ExerciseGuide(
    muscles: 'Chest, front delts, triceps',
    setup: 'Sit on a flat bench with the dumbbells on your thighs, then kick them up as you lie back.',
    steps: [
      'Feet flat on the floor, shoulder blades pulled back and down.',
      'Lower the dumbbells to the sides of your chest, elbows tucked at about 45°.',
      'Press up evenly until your arms are straight.',
      'Keep both sides moving at the same speed.',
    ],
    mistakes: ['Flaring your elbows out wide.', 'Lowering too fast.', 'Lifting your hips off the bench.'],
    video: 'flat dumbbell bench press',
  ),
  'Cable Chest Fly': ExerciseGuide(
    muscles: 'Chest',
    setup: 'Set both pulleys to shoulder height. Step forward with one foot, handles in your hands.',
    steps: [
      'Start with your arms open wide and a slight bend in the elbows.',
      'Bring your hands together in a wide hugging arc.',
      'Meet at chest height and squeeze your chest for a second.',
      'Open slowly until your chest stretches.',
    ],
    mistakes: [
      'Bending the elbows more and turning it into a press.',
      'Letting the cables pull your arms too far back.',
      'Leaning forward a lot.',
    ],
    video: 'cable chest fly',
  ),
  'Cable Bicep Curls': ExerciseGuide(
    muscles: 'Biceps',
    setup: 'Attach a straight or EZ bar to the low pulley. Stand close, arms straight.',
    steps: [
      'Pin your elbows by your sides.',
      'Curl the bar toward your shoulders.',
      'Squeeze at the top for a second.',
      'Lower slowly until your arms are straight.',
    ],
    mistakes: ['Leaning back to finish the rep.', 'Elbows moving forward.', 'Rushing the lowering part.'],
    video: 'cable bicep curl',
  ),
  'Tricep Dips / Dip Machine': ExerciseGuide(
    muscles: 'Triceps, chest, front delts',
    setup: 'Dip bars: hold the bars and lift yourself up with arms straight. Machine: sit and grip the handles.',
    steps: [
      'Keep your body upright to put the work on your triceps.',
      'Bend your elbows and lower until they reach about 90°.',
      'Push back up until your arms are straight.',
      'Keep your shoulders down and away from your ears.',
    ],
    mistakes: [
      'Going much deeper than 90°, which strains the shoulders.',
      'Elbows flaring out wide.',
      'Swinging your legs.',
    ],
    video: 'tricep dips',
  ),
  'DB Shoulder Press': ExerciseGuide(
    muscles: 'Front and side delts, triceps',
    setup: 'Sit on a bench set upright. Hold the dumbbells at shoulder height, palms facing forward.',
    steps: [
      'Brace your core and keep your back against the bench.',
      'Press the dumbbells up until your arms are almost straight.',
      "Don't lock your elbows at the top.",
      'Lower with control to about chin height.',
    ],
    mistakes: ['Arching your lower back.', 'Banging the dumbbells together.', 'Going too low and losing tension.'],
    video: 'seated dumbbell shoulder press',
  ),
};

const _lats = 'Lats (the width of your back), biceps, rear delts';
const _hackSquatMuscles = 'Quads, glutes, adductors';

ExerciseGuide? guideFor(String exercise) => exerciseGuides[exercise];

/// The exercise's page on MuscleWiki (musclewiki.com), with videos from the
/// front and side. Each page was checked to exist.
const _muscleWiki = <String, String>{
  'Incline DB Press': 'dumbbell-incline-bench-press',
  'Chest Press Machine': 'machine-chest-press',
  'Machine Shoulder Press': 'machine-overhand-overhead-press',
  'DB Lateral Raises': 'dumbbell-lateral-raise',
  'Lateral Raises': 'dumbbell-lateral-raise',
  'Cable Triceps Pushdown': 'cable-rope-pushdown',
  'Overhead Rope Extension': 'cable-rope-overhead-tricep-extension',
  'Lat Pulldown': 'machine-pulldown',
  'Lat Pulldown (Neutral Grip)': 'neutral-pulldown',
  'Chest-Supported Row': 'dumbbell-laying-incline-row',
  'Seated Row': 'machine-seated-cable-row',
  'Rear Delt Fly': 'machine-reverse-fly',
  'Dumbbell Curls': 'dumbbell-curl',
  'Incline DB Curls': 'dumbbell-incline-curl',
  'Back Squat / Hack Squat': 'machine-hack-squat',
  'Front Squat / Hack Squat': 'barbell-front-squat-bodybuilding',
  'Leg Press': 'machine-leg-press',
  'Leg Extension': 'machine-leg-extension',
  'Hamstring Curl': 'machine-hamstring-curl',
  'Calf Raise': 'machine-standing-calf-raises',
  'Flat DB Press': 'dumbbell-bench-press',
  'Cable Chest Fly': 'cable-pec-fly',
  'Cable Bicep Curls': 'cable-bar-curl',
  'Tricep Dips / Dip Machine': 'parralel-bar-dips',
  'DB Shoulder Press': 'dumbbell-seated-overhead-press',
};

Uri? muscleWikiUrl(String exercise) {
  final slug = _muscleWiki[exercise];
  return slug == null ? null : Uri.https('musclewiki.com', '/exercise/$slug');
}
