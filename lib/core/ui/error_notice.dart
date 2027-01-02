import 'package:flutter/material.dart';

import '../constants/colors.dart';
import '../utils/error_info.dart';

/// The one look of every error in the app: what did not work, the reason and
/// the solution. Give it any error text; the technical part never shows.
/// [title] replaces the title of the text, an empty one hides it.
class ErrorNotice extends StatelessWidget {
  ErrorNotice(
    String message, {
    super.key,
    String? title,
    this.onRetry,
    this.margin = EdgeInsets.zero,
  }) : info = _named(ErrorInfo.parse(message), title);

  /// For more than one problem at a time, such as wrong marks of some
  /// students: [reason] may have several lines.
  ErrorNotice.of({
    super.key,
    required String reason,
    required String solution,
    String title = '',
    this.onRetry,
    this.margin = EdgeInsets.zero,
  }) : info = ErrorInfo(title: title, reason: reason, solution: solution);

  final ErrorInfo info;
  final VoidCallback? onRetry;
  final EdgeInsetsGeometry margin;

  static ErrorInfo _named(ErrorInfo info, String? title) =>
      title == null ? info : info.withTitle(title);

  static const Color red = Color(0xFFB3261E);
  static const Color _paper = Color(0xFFFFF4F3);
  static const Color _line = Color(0xFFF2C4C0);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: margin,
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: _paper,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ErrorLines(info),
            if (onRetry != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Try again'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Takes the place of a part of a page that could not be drawn.
class BrokenPart extends StatelessWidget {
  const BrokenPart({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ErrorNotice.of(
            reason: 'This part of the page could not be shown.',
            solution: 'Go back and open the page again. If it comes again, '
                'install the newest app or send a screenshot to the admin.',
          ),
        ),
      ),
    );
  }
}

/// Title, reason and solution under each other, without a box around it.
class ErrorLines extends StatelessWidget {
  const ErrorLines(this.info, {super.key, this.onDark = false});

  final ErrorInfo info;

  /// True on the red bar at the bottom of the screen.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (info.title.isNotEmpty) ...[
          Text(
            info.title,
            style: TextStyle(
              color: onDark ? Colors.white : AppColors.primary,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
        ],
        _row(
          icon: Icons.error_outline_rounded,
          iconColor: onDark ? Colors.white : ErrorNotice.red,
          label: 'Reason',
          labelColor: onDark ? const Color(0xFFFFDAD6) : ErrorNotice.red,
          text: info.reason,
        ),
        const SizedBox(height: 8),
        _row(
          icon: Icons.lightbulb_outline_rounded,
          iconColor: onDark ? AppColors.accent : const Color(0xFF1B7A3D),
          label: 'Solution',
          labelColor: onDark ? const Color(0xFFFFE08A) : const Color(0xFF1B7A3D),
          text: info.solution,
        ),
      ],
    );
  }

  Widget _row({
    required IconData icon,
    required Color iconColor,
    required String label,
    required Color labelColor,
    required String text,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 20, color: iconColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$label\n',
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextSpan(text: text),
              ],
            ),
            style: TextStyle(
              color: onDark ? Colors.white : AppColors.textPrimary,
              fontSize: 14,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}
