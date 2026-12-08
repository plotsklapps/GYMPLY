import 'package:gymply/data/exercise_anatomy_data.dart';

/// Specific anatomical muscles backed by transparent WebP illustrations in
/// `assets/images/muscles/`.
///
/// Each enum entry pairs its anatomical Latin [label] with its exact
/// [assetPath] so UI widgets never assemble asset paths from raw strings.
enum DetailedMuscle {
  /// Overall chest (pectoralis major, front view).
  chest('Pectoralis Major', 'assets/images/muscles/chest.webp'),

  /// Clavicular head of the pectoralis major.
  pectoralisClavicular(
    'Pectoralis Clavicular',
    'assets/images/muscles/pectoralis_clavicular.webp',
  ),

  /// Sternal head of the pectoralis major.
  pectoralisSternal(
    'Pectoralis Sternal',
    'assets/images/muscles/pectoralis_sternal.webp',
  ),

  /// Lateral / overall deltoid (side view).
  deltoids('Deltoid Lateral', 'assets/images/muscles/deltoids.webp'),

  /// Anterior deltoid head.
  deltoidsFront(
    'Deltoid Anterior',
    'assets/images/muscles/deltoids_front.webp',
  ),

  /// Posterior deltoid head.
  deltoidsRear('Deltoid Posterior', 'assets/images/muscles/deltoids_rear.webp'),

  /// Biceps brachii.
  biceps('Biceps Brachii', 'assets/images/muscles/biceps.webp'),

  /// Brachialis (deep elbow flexor beneath the biceps).
  brachialis('Brachialis', 'assets/images/muscles/brachialis.webp'),

  /// Brachioradialis (forearm elbow flexor).
  brachioradialis(
    'Brachioradialis',
    'assets/images/muscles/brachioradialis.webp',
  ),

  /// Triceps brachii.
  triceps('Triceps Brachii', 'assets/images/muscles/triceps.webp'),

  /// Forearm wrist flexors.
  wristFlexors('Flexor Carpi', 'assets/images/muscles/wrist_flexors.webp'),

  /// Forearm wrist extensors.
  wristExtensors(
    'Extensor Carpi',
    'assets/images/muscles/wrist_extensors.webp',
  ),

  /// Latissimus dorsi.
  lats('Latissimus Dorsi', 'assets/images/muscles/lats.webp'),

  /// Overall trapezius (back view).
  trapezius('Trapezius', 'assets/images/muscles/trapezius.webp'),

  /// Superior (descending) trapezius fibers.
  trapeziusUpper(
    'Trapezius Superior',
    'assets/images/muscles/trapezius_upper.webp',
  ),

  /// Middle (transverse) trapezius fibers.
  trapeziusMiddle(
    'Trapezius Medius',
    'assets/images/muscles/trapezius_middle.webp',
  ),

  /// Inferior (ascending) trapezius fibers.
  trapeziusLower(
    'Trapezius Inferior',
    'assets/images/muscles/trapezius_lower.webp',
  ),

  /// Infraspinatus (external rotator cuff).
  infraspinatus('Infraspinatus', 'assets/images/muscles/infraspinatus.webp'),

  /// Teres major.
  teresMajor('Teres Major', 'assets/images/muscles/teres_major.webp'),

  /// Teres minor (external rotator cuff).
  teresMinor('Teres Minor', 'assets/images/muscles/teres_minor.webp'),

  /// Levator scapulae.
  levatorScapulae(
    'Levator Scapulae',
    'assets/images/muscles/levator_scapulae.webp',
  ),

  /// Cervical neck musculature.
  neck('Cervicales', 'assets/images/muscles/neck.webp'),

  /// Rectus abdominis.
  rectusAbdominis(
    'Rectus Abdominis',
    'assets/images/muscles/rectus_abdominis.webp',
  ),

  /// Internal & external abdominal obliques.
  obliques('Obliquus Abdominis', 'assets/images/muscles/obliques.webp'),

  /// Serratus anterior.
  serratusAnterior(
    'Serratus Anterior',
    'assets/images/muscles/serratus_anterior.webp',
  ),

  /// Quadriceps femoris.
  quadriceps('Quadriceps Femoris', 'assets/images/muscles/quadriceps.webp'),

  /// Posterior thigh / hamstring complex.
  hamstrings('Biceps Femoris', 'assets/images/muscles/hamstrings.webp'),

  /// Gluteus maximus.
  gluteusMaximus(
    'Gluteus Maximus',
    'assets/images/muscles/gluteus_maximus.webp',
  ),

  /// Gluteus medius.
  gluteusMedius('Gluteus Medius', 'assets/images/muscles/gluteus_medius.webp'),

  /// Hip adductor group.
  hipAdductors('Adductores', 'assets/images/muscles/hip_adductors.webp'),

  /// Hip flexor complex.
  hipFlexors('Psoas Major', 'assets/images/muscles/hip_flexors.webp'),

  /// Iliopsoas.
  iliopsoas('Iliopsoas', 'assets/images/muscles/iliopsoas.webp'),

  /// Tensor fasciae latae.
  tensorFasciaeLatae(
    'Tensor Fasciae Latae',
    'assets/images/muscles/tensor_fasciae_latae.webp',
  ),

  /// Sartorius.
  sartorius('Sartorius', 'assets/images/muscles/sartorius.webp'),

  /// Gastrocnemius.
  gastrocnemius('Gastrocnemius', 'assets/images/muscles/gastrocnemius.webp'),

  /// Soleus.
  soleus('Soleus', 'assets/images/muscles/soleus.webp'),

  /// Tibialis anterior.
  tibialisAnterior(
    'Tibialis Anterior',
    'assets/images/muscles/tibialis_anterior.webp',
  ),

  /// Full-body compound / conditioning effort.
  fullbody('Full Body', 'assets/images/muscles/fullbody.webp');

  /// Creates a [DetailedMuscle] entry with its anatomical [label] and
  /// [assetPath].
  const DetailedMuscle(this.label, this.assetPath);

  /// Anatomical muscle name shown beneath the illustration.
  final String label;

  /// Bundled WebP asset path inside `assets/images/muscles/`.
  final String assetPath;
}

/// Offline anatomical breakdown for a single exercise: its primary [target]
/// muscle and between 0 and 3 secondary [synergists].
class ExerciseAnatomy {
  /// Creates an immutable [ExerciseAnatomy] mapping.
  const ExerciseAnatomy(
    this.target, [
    this.synergists = const <DetailedMuscle>[],
  ]);

  /// Primary muscle targeted by the exercise.
  final DetailedMuscle target;

  /// Up to 3 supporting synergist muscles assisted during the movement.
  final List<DetailedMuscle> synergists;
}

/// Looks up the pre-generated [ExerciseAnatomy] for [exerciseId] in O(1) time.
///
/// Falls back to a sensible default based on [fallbackMuscle] if an exercise
/// ID is ever added without regenerating [kExerciseAnatomyMap].
ExerciseAnatomy getExerciseAnatomy(int exerciseId, {String? fallbackMuscle}) {
  final ExerciseAnatomy? mapped = kExerciseAnatomyMap[exerciseId];
  if (mapped != null) return mapped;

  return switch ((fallbackMuscle ?? '').trim().toLowerCase()) {
    'chest' => const ExerciseAnatomy(DetailedMuscle.chest),
    'back' => const ExerciseAnatomy(DetailedMuscle.lats),
    'shoulders' || 'shoulder' => const ExerciseAnatomy(DetailedMuscle.deltoids),
    'legs' || 'leg' => const ExerciseAnatomy(DetailedMuscle.quadriceps),
    'biceps' => const ExerciseAnatomy(DetailedMuscle.biceps),
    'triceps' => const ExerciseAnatomy(DetailedMuscle.triceps),
    'forearms' ||
    'forearm' => const ExerciseAnatomy(DetailedMuscle.wristFlexors),
    'abs' => const ExerciseAnatomy(DetailedMuscle.rectusAbdominis),
    'neck' => const ExerciseAnatomy(DetailedMuscle.neck),
    _ => const ExerciseAnatomy(DetailedMuscle.fullbody),
  };
}
