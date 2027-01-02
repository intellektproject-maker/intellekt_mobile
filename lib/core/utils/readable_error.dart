import 'error_info.dart';

/// Turns any error into "Reason: ...\nSolution: ..." in simple words.
///
/// [title] says what the person tried to do, for example
/// "Could not save marks". Show the text with `ErrorNotice`.
String readableError(Object error, {String title = ''}) =>
    ErrorInfo.from(error, title: title).text;
