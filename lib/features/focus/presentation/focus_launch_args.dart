import 'package:equatable/equatable.dart';

/// Optional launch configuration passed when opening the focus screen.
class FocusLaunchArgs extends Equatable {
  const FocusLaunchArgs({
    this.taskId,
    this.taskTitle,
    this.initialMinutes,
  });

  final String? taskId;
  final String? taskTitle;
  final int? initialMinutes;

  @override
  List<Object?> get props => [taskId, taskTitle, initialMinutes];
}
