import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:gymply/modals/addimage_modal.dart';
import 'package:gymply/modals/sharetosocials_modal.dart';
import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/models/routine_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/stretch_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/image_service.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/routine_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/theme/icons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

class SaveWorkoutModal extends StatefulWidget {
  const SaveWorkoutModal({super.key});

  @override
  State<SaveWorkoutModal> createState() {
    return _SaveWorkoutModalState();
  }
}

class _SaveWorkoutModalState extends State<SaveWorkoutModal> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final FocusNode _titleFocusNode = FocusNode();
  final FocusNode _notesFocusNode = FocusNode();

  bool _isRoutineOrigin = false;
  bool _saveAsRoutine = false;
  bool _keepRoutineValues = true;
  String _originRoutineTitle = '';
  String? _originRoutineId;

  late final String _suggestedTitle;
  bool _isTitleFocused = false;

  final int _maxTitleLength = 40;
  final int _maxNoteLength = 150;

  // To store up to two image filenames (relative paths).
  final List<String?> _imageFilenames = <String?>[null, null];

  @override
  void initState() {
    super.initState();
    final Workout workout = sActiveWorkout.value;

    if (workout.routineId != null && workout.routineId!.isNotEmpty) {
      _isRoutineOrigin = true;
      _saveAsRoutine = true;
      _originRoutineId = workout.routineId;

      final Routine? origin = sRoutines.value
          .where((Routine r) => r.id == workout.routineId)
          .firstOrNull;
      _originRoutineTitle = origin?.title ?? workout.title;
    }

    _suggestedTitle = workout.title.isNotEmpty
        ? workout.title
        : DateTime.now().defaultWorkoutTitle;

    // Leave title empty so suggested title appears as hintText.
    if (workout.title.isNotEmpty &&
        workout.title != DateTime.now().defaultWorkoutTitle) {
      _titleController.text = workout.title;
    }

    _notesController.text = workout.notes;
    for (int i = 0; i < workout.imagePaths.length && i < 2; i++) {
      _imageFilenames[i] = workout.imagePaths[i];
    }

    _titleFocusNode.addListener(_onTitleFocusChange);
  }

  void _onTitleFocusChange() {
    if (_titleFocusNode.hasFocus != _isTitleFocused) {
      setState(() {
        _isTitleFocused = _titleFocusNode.hasFocus;
      });
    }
  }

  @override
  void dispose() {
    _titleFocusNode.removeListener(_onTitleFocusChange);
    // Kill controllers.
    _titleController.dispose();
    _notesController.dispose();
    _titleFocusNode.dispose();
    _notesFocusNode.dispose();
    super.dispose();
  }

  Future<void> _pickImage(int index) async {
    // Modal to choose phone gallery or camera.
    final ImageSource? source = await addImageModal(context);

    if (source != null) {
      final String? filename = await imageService.pickAndSaveImage(source);
      if (filename != null) {
        setState(() {
          _imageFilenames[index] = filename;
        });
      }
    }
  }

  void _removeImage(int index) {
    setState(() {
      _imageFilenames[index] = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String formattedDate = DateFormat.yMMMMd().format(DateTime.now());

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                'SAVE WORKOUT',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              onPressed: () {
                // Pop and return false.
                Navigator.pop(context, false);
              },
              icon: const Icon(IconUtils.close),
            ),
          ],
        ),
        const Divider(),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Text(
                      formattedDate,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.secondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Title Field.
                TextField(
                  controller: _titleController,
                  focusNode: _titleFocusNode,
                  textCapitalization: TextCapitalization.sentences,
                  onTapOutside: (PointerDownEvent event) {
                    _titleFocusNode.unfocus();
                  },
                  decoration: InputDecoration(
                    hintText: _isTitleFocused ? null : _suggestedTitle,
                  ),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLength: _maxTitleLength,
                  buildCounter:
                      (
                        BuildContext context, {
                        required int currentLength,
                        required bool isFocused,
                        int? maxLength,
                      }) {
                        return Text(
                          '${_maxTitleLength - currentLength} / $_maxTitleLength',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: currentLength >= _maxTitleLength
                                ? theme.colorScheme.error
                                : theme.colorScheme.primary,
                          ),
                        );
                      },
                ),

                const SizedBox(height: 16),

                // Notes field.
                TextField(
                  controller: _notesController,
                  focusNode: _notesFocusNode,
                  textCapitalization: TextCapitalization.sentences,
                  onTapOutside: (PointerDownEvent event) {
                    _notesFocusNode.unfocus();
                  },
                  decoration: const InputDecoration(hintText: 'How did it go?'),
                  maxLines: 3,
                  maxLength: _maxNoteLength,
                  buildCounter:
                      (
                        BuildContext context, {
                        required int currentLength,
                        required bool isFocused,
                        required int? maxLength,
                      }) {
                        return Text(
                          '${_maxNoteLength - currentLength} / $_maxNoteLength',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: currentLength >= _maxNoteLength
                                ? theme.colorScheme.error
                                : theme.colorScheme.primary,
                          ),
                        );
                      },
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    for (int i = 0; i < 2; i++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: i == 0 ? 0 : 4,
                            right: i == 1 ? 0 : 4,
                          ),
                          child: InkWell(
                            onTap: () async {
                              await _pickImage(i);
                            },
                            child: Card(
                              clipBehavior: Clip.antiAlias,
                              child: SizedBox(
                                height: 160,
                                child: _imageFilenames[i] == null
                                    ? const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: <Widget>[
                                          Icon(IconUtils.image),
                                          SizedBox(height: 8),
                                          Text('Add image'),
                                        ],
                                      )
                                    : FutureBuilder<String>(
                                        future: imageService.getAbsolutePath(
                                          _imageFilenames[i]!,
                                        ),
                                        builder:
                                            (
                                              BuildContext context,
                                              AsyncSnapshot<String> snapshot,
                                            ) {
                                              if (snapshot.hasData) {
                                                return Stack(
                                                  fit: StackFit.expand,
                                                  children: <Widget>[
                                                    if (kIsWeb)
                                                      Image.network(
                                                        snapshot.data!,
                                                        fit: BoxFit.cover,
                                                      )
                                                    else
                                                      Image.file(
                                                        File(snapshot.data!),
                                                        fit: BoxFit.cover,
                                                      ),
                                                    Positioned(
                                                      top: 4,
                                                      right: 4,
                                                      child: CircleAvatar(
                                                        backgroundColor:
                                                            Colors.black54,
                                                        radius: 16,
                                                        child: IconButton(
                                                          padding:
                                                              EdgeInsets.zero,
                                                          icon: Icon(
                                                            IconUtils.delete,
                                                            color: theme
                                                                .colorScheme
                                                                .error,
                                                          ),
                                                          onPressed: () {
                                                            _removeImage(i);
                                                          },
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                );
                                              }
                                              return const Center(
                                                child:
                                                    CircularProgressIndicator(),
                                              );
                                            },
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),

                // Save as Routine / Update Routine Switch.
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _isRoutineOrigin
                        ? 'Update Routine Template'
                        : 'Save as New Routine',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    _isRoutineOrigin
                        ? (_saveAsRoutine
                              ? "Update the '$_originRoutineTitle' routine "
                                    'template in your list.'
                              : "Leave the '$_originRoutineTitle' routine "
                                    'template unchanged.')
                        : (_saveAsRoutine
                              ? 'Store this workout as a new reusable '
                                    'template in Routines.'
                              : 'Do not save a new routine template.'),
                  ),
                  value: _saveAsRoutine,
                  onChanged: (bool value) {
                    setState(() {
                      _saveAsRoutine = value;
                    });
                  },
                ),
                if (_saveAsRoutine)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      _isRoutineOrigin
                          ? "Include Today's New Weights & Reps"
                          : 'Include Sets, Reps & Weight Values',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      _isRoutineOrigin
                          ? (_keepRoutineValues
                                ? "Template will be updated with today's "
                                      'new weights and reps.'
                                : 'Template will keep its original saved '
                                      'weights and reps.')
                          : (_keepRoutineValues
                                ? "New template will include today's sets, "
                                      'reps, and weights.'
                                : 'New template will contain empty exercise '
                                      'selections without sets.'),
                    ),
                    value: _keepRoutineValues,
                    onChanged: (bool value) {
                      setState(() {
                        _keepRoutineValues = value;
                      });
                    },
                  ),

                const SizedBox(height: 24),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(context, false);
                        },
                        child: const Text('CANCEL'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          await HapticFeedback.mediumImpact();

                          // Filter out null values for saving.
                          final List<String> imagesToSave = _imageFilenames
                              .where((String? path) => path != null)
                              .cast<String>()
                              .toList();

                          // If title field is left empty/unchanged, use suggested title.
                          final bool isTitleEmpty = _titleController.text
                              .trim()
                              .isEmpty;
                          final String titleToSave = isTitleEmpty
                              ? _suggestedTitle
                              : _titleController.text.trim();

                          // Save as Routine template if enabled.
                          if (_saveAsRoutine) {
                            List<WorkoutExercise> routineExercises =
                                <WorkoutExercise>[];

                            if (_isRoutineOrigin && !_keepRoutineValues) {
                              // Retain original routine exercises from
                              // sRoutines.value
                              final Routine? origin = sRoutines.value
                                  .where(
                                    (Routine r) => r.id == _originRoutineId,
                                  )
                                  .firstOrNull;
                              if (origin != null) {
                                routineExercises = List<WorkoutExercise>.from(
                                  origin.exercises,
                                );
                              } else {
                                routineExercises = List<WorkoutExercise>.from(
                                  sActiveWorkout.value.exercises,
                                );
                              }
                            } else {
                              for (final WorkoutExercise ex
                                  in sActiveWorkout.value.exercises) {
                                if (_keepRoutineValues) {
                                  routineExercises.add(ex.copyWith());
                                } else {
                                  if (ex is StrengthExercise) {
                                    routineExercises.add(
                                      ex.copyWith(sets: <StrengthSet>[]),
                                    );
                                  } else if (ex is CardioExercise) {
                                    routineExercises.add(
                                      ex.copyWith(sets: <CardioSet>[]),
                                    );
                                  } else if (ex is StretchExercise) {
                                    routineExercises.add(
                                      ex.copyWith(sets: <StretchSet>[]),
                                    );
                                  } else {
                                    routineExercises.add(ex.copyWith());
                                  }
                                }
                              }
                            }

                            final String routineIdToUse =
                                _isRoutineOrigin && _originRoutineId != null
                                ? _originRoutineId!
                                : const Uuid().v4();

                            final Routine routineToSave = Routine(
                              id: routineIdToUse,
                              title: titleToSave,
                              exercises: routineExercises,
                              notes: _notesController.text.trim(),
                            );

                            if (_isRoutineOrigin) {
                              await routineService.updateRoutine(
                                routineToSave,
                                silent: true,
                              );
                            } else {
                              await routineService.saveRoutine(
                                routineToSave,
                                silent: true,
                              );
                            }
                          }

                          // Save current workout.
                          await workoutService.finishWorkout(
                            title: titleToSave,
                            notes: _notesController.text.trim(),
                            imagePaths: imagesToSave,
                          );

                          if (context.mounted) {
                            // Close the current modal.
                            Navigator.pop(context, true);

                            // Open the Share sheet.
                            await ModalService.showModal(
                              context: context,
                              child: ShareToSocialsModal(
                                workout: sActiveWorkout.value,
                              ),
                            );
                          }
                        },
                        child: const Text('SAVE'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
