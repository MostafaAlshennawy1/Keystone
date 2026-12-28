import 'package:equatable/equatable.dart';

/// Optional launch configuration passed when opening the focus screen.
class FocusLaunchArgs extends Equatable {
  const FocusLaunchArgs({
    this.taskId,
    this.taskTitle,
    this.initialMinutes,
    this.kind = 'focus',
  });

  final String? taskId;
  final String? taskTitle;
  final int? initialMinutes;
  final String kind;

  @override
  List<Object?> get props => [taskId, taskTitle, initialMinutes, kind];
}
