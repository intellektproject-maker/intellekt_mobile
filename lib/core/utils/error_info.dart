import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

/// What every error in the app tells the person: why it happened and what
/// to do now. Never the long technical text.
///
/// The text form is always
/// ```
/// Could not save test
/// Reason: No internet connection.
/// Solution: Turn on mobile data or Wi-Fi, then try again.
/// ```
/// so a message can travel through the app as a plain String and
/// [ErrorInfo.parse] can take it apart again.
class ErrorInfo implements Exception {
  const ErrorInfo({
    required this.reason,
    required this.solution,
    this.title = '',
    this.raw = '',
  });

  /// What the person tried to do, for example "Could not save test".
  final String title;
  final String reason;

  final String solution;

  /// The server's own words, for code that has to check them. Not for the
  /// screen.
  final String raw;

  String get text => [
        if (title.isNotEmpty) title,
        'Reason: $reason',
        'Solution: $solution',
      ].join('\n');

  @override
  String toString() => text;

  ErrorInfo withTitle(String value) => ErrorInfo(
        title: _clean(value).replaceFirst(RegExp(r'[.:]$'), ''),
        reason: reason,
        solution: solution,
        raw: raw,
      );

  // ==========================================================
  // From an error that was caught
  // ==========================================================

  factory ErrorInfo.from(Object error, {String title = ''}) {
    final info = _explain(error);
    return title.isEmpty ? info : info.withTitle(title);
  }

  static ErrorInfo _explain(Object error) {
    if (error is ErrorInfo) return error;
    if (error is DioException) return _explainDio(error);
    if (error is TimeoutException) return _slow(saving: false);
    if (error is HandshakeException || error is TlsException) return _unsafe;
    if (error is SocketException || error is HttpException) return _offline;
    if (error is FileSystemException) return _file;
    if (error is MissingPluginException) return _oldApp;
    if (error is PlatformException) {
      final text = _clean(error.message ?? '');
      return _isTechnical(text) ? _appProblem : ErrorInfo.parse(text);
    }
    // Mistakes inside the app or an answer with an unexpected shape.
    if (error is Error || error is FormatException) return _appProblem;
    return ErrorInfo.parse(error.toString());
  }

  static ErrorInfo _explainDio(DioException error) {
    final saving = error.requestOptions.method.toUpperCase() != 'GET';
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
        return _slow(saving: false);
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return _slow(saving: saving);
      case DioExceptionType.connectionError:
        return _offline;
      case DioExceptionType.badCertificate:
        return _unsafe;
      case DioExceptionType.cancel:
        return const ErrorInfo(
          reason: 'This was stopped before it was finished.',
          solution: 'Try again.',
        );
      default:
        break;
    }

    final response = error.response;
    final inner = error.error;
    if (response == null) {
      return inner != null && inner is! DioException
          ? _explain(inner)
          : _offline;
    }

    final status = response.statusCode ?? 0;
    final message = _serverMessage(response.data);
    if (message.isNotEmpty) {
      final rule = _ruleFor(message);
      if (rule != null) return rule.apply(message);
      // The short message says nothing useful; the details sometimes do.
      final data = response.data;
      final details = data is Map ? _clean('${data['details'] ?? ''}') : '';
      if (details.isNotEmpty) {
        final rule =
            _isTechnical(details) ? _databaseRule(details) : _ruleFor(details);
        if (rule != null) return rule.apply(details);
      }
      if (status >= 500) return _serverProblem(message);
      if (!_isTechnical(message)) {
        if (_tellsWhatToDo.hasMatch(message)) return _stepMissing(message);
        return ErrorInfo(
          reason: _sentence(message),
          solution: _solutionForStatus(status),
          raw: message,
        );
      }
    } else if (status == 404 && response.data is String) {
      // An HTML page instead of an answer: the app asked for an address the
      // server no longer has. That happens with an old app.
      return _oldApp;
    }
    return _forStatus(status, message);
  }

  /// The sentence the server sent, or an empty text.
  static String _serverMessage(Object? data) {
    if (data is Map) {
      for (final key in const ['error', 'message', 'detail', 'details']) {
        final value = data[key];
        if (value == null || value is Map || value is List) continue;
        final text = _clean(value.toString());
        if (text.isNotEmpty) return text;
      }
      return '';
    }
    if (data is String) {
      final text = _clean(data);
      if (text.isNotEmpty && text.length < 200 && !text.startsWith('<')) {
        return text;
      }
    }
    return '';
  }

  // ==========================================================
  // From a text
  // ==========================================================

  static final RegExp _parts = RegExp(
    r'^(.*?)[\s:.]*\bReason: (.*?)\s*\n\s*Solution: (.*)$',
    dotAll: true,
  );
  static final RegExp _couldNot = RegExp(
    r'^((?:could not|cannot|can not|unable to|failed to)\b[^:\n]{2,80}?):\s+(.+)$',
    caseSensitive: false,
    dotAll: true,
  );

  /// Reads a message of the app or the server. Finds the reason and the
  /// solution for messages that do not carry them yet.
  factory ErrorInfo.parse(String message) {
    final text = _clean(message);
    final parts = _parts.firstMatch(text);
    if (parts != null) {
      return ErrorInfo(
        title: _clean(parts.group(1)!),
        reason: _clean(parts.group(2)!),
        solution: _clean(parts.group(3)!),
        raw: text,
      );
    }
    if (text.isEmpty) return _appProblem;

    // "Could not save test: <why>"
    final action = _couldNot.firstMatch(text);
    if (action != null) {
      return ErrorInfo.parse(action.group(2)!).withTitle(action.group(1)!);
    }

    final rule = _ruleFor(text);
    if (rule != null) return rule.apply(text);
    if (_isTechnical(text)) {
      return (_databaseRule(text)?.apply(text)) ?? _appProblem;
    }
    if (_tellsWhatToDo.hasMatch(text)) return _stepMissing(text);
    if (_failedTo.hasMatch(text)) {
      return ErrorInfo(
        reason: _sentence(
          'Could not ${_plainAction(text.replaceFirst(_failedTo, ''))}',
        ),
        solution: 'Check your internet and try again. If it comes again, '
            'send a screenshot to the admin.',
        raw: text,
      );
    }
    return ErrorInfo(
      reason: _sentence(text),
      solution: 'Check the details and try again.',
      raw: text,
    );
  }

  /// True for a text made by this class.
  static bool isErrorText(String message) => _parts.hasMatch(message);

  /// True for a message that tells about a problem, so that it needs a
  /// reason and a solution. "Test posted" or "PDF export was cancelled" are
  /// only news.
  static bool isProblem(String message) =>
      isErrorText(message) ||
      (_problemWords.hasMatch(message) && !_newsWords.hasMatch(message));

  static final RegExp _problemWords = RegExp(
    r"\b(fail|failed|error|exception|unable|cannot|can't|could not|invalid|"
    r'incorrect|wrong|required|please|missing|must|no longer|not|already|'
    r'unavailable|unsupported|protected)\b|'
    r'^(there are )?no\b|^(select|enter|choose|load|pick|complete)\b',
    caseSensitive: false,
  );
  static final RegExp _newsWords = RegExp(
    r'cancelled|will be added|will be available|\bsent\b|\bsubmitted\b(?!.*already)|'
    r'^(?!.*\bnot\b).*successfully|is approved|already approved',
    caseSensitive: false,
  );

  // ==========================================================
  // Fixed answers
  // ==========================================================

  static const ErrorInfo _offline = ErrorInfo(
    reason: 'No internet connection, or the server cannot be reached.',
    solution: 'Turn on mobile data or Wi-Fi, then try again.',
  );

  static const ErrorInfo _unsafe = ErrorInfo(
    reason: 'The phone could not make a safe connection.',
    solution: 'Check that the date and time of the phone are right, or use '
        'another network. Then try again.',
  );

  static const ErrorInfo _oldApp = ErrorInfo(
    reason: 'This app is too old for the server.',
    solution: 'Install the newest Genie Campus app. If you already have it, '
        'send a screenshot to the admin.',
  );

  static const ErrorInfo _appProblem = ErrorInfo(
    reason: 'The app got an answer it could not read.',
    solution: 'Close the app, open it and try again. If it comes again, '
        'install the newest app or send a screenshot to the admin.',
  );

  static const ErrorInfo _file = ErrorInfo(
    reason: 'The file could not be saved or opened on this phone.',
    solution: 'Check that the phone has free space, then try again.',
  );

  /// "Select a slot" is the solution itself. The reason comes out of it:
  /// "Slot is not chosen."
  static ErrorInfo _stepMissing(String text) {
    final step = text
        .replaceFirst(RegExp(r'^please\s+', caseSensitive: false), '')
        .trim();
    var reason = 'One step is missing.';
    final parts = _shortStep.firstMatch(step);
    if (RegExp(r'^enter marks', caseSensitive: false).hasMatch(step)) {
      reason = 'Some marks are empty or not right.';
    } else if (RegExp(r'^complete', caseSensitive: false).hasMatch(step)) {
      reason = 'Some boxes are empty.';
    } else if (parts != null) {
      final what = parts.group(2)!;
      final be = RegExp(r',| and |[^s]s$').hasMatch(what) ? 'are' : 'is';
      final choose = !RegExp(r'enter|type|fill', caseSensitive: false)
          .hasMatch(parts.group(1)!);
      reason = _sentence('$what $be ${choose ? 'not chosen' : 'empty'}');
    }
    return ErrorInfo(reason: reason, solution: _sentence(step), raw: text);
  }

  static final RegExp _shortStep = RegExp(
    r'^(select|choose|pick|enter|type|fill in)\s+(?:(?:a|an|the|your)\s+)?'
    r'((?:(?! for | before | or | to |;|\().){2,70}?)'
    r'(?: to continue| first| for this test| for the \w+ class)?[.]?$',
    caseSensitive: false,
  );

  static ErrorInfo _slow({required bool saving}) => ErrorInfo(
        reason: 'The internet is slow or the server did not answer in time.',
        solution: saving
            ? 'Refresh the page and check if it was saved. If not, try again.'
            : 'Check your internet, wait 1 minute and try again.',
      );

  static ErrorInfo _serverProblem(String message) {
    final what = _failedTo.hasMatch(message) && !_isTechnical(message)
        ? _plainAction(message.replaceFirst(_failedTo, ''))
        : '';
    return ErrorInfo(
      reason: what.isEmpty
          ? 'The server had a problem.'
          : 'The server had a problem. It could not $what.',
      solution: 'Wait 1 minute and try again. If it comes again, send a '
          'screenshot to the admin.',
      raw: message,
    );
  }

  static String _solutionForStatus(int status) {
    switch (status) {
      case 401:
        return 'Log out, log in again and try once more.';
      case 403:
        return 'Ask the admin to do this or to give you access.';
      case 404:
        return 'Refresh the page and try again. It may be changed or deleted.';
      case 409:
        return 'Refresh the page, check the newest details and try again.';
      case 429:
        return 'Wait a few minutes, then try again.';
      default:
        return 'Check the details and try again.';
    }
  }

  static ErrorInfo _forStatus(int status, String message) {
    final String reason;
    switch (status) {
      case 401:
        reason = 'Your login has ended or is not right.';
      case 403:
        reason = 'You do not have permission for this.';
      case 404:
        reason = 'This was not found on the server.';
      case 408:
      case 504:
        return _slow(saving: false);
      case 409:
        reason = 'Someone else changed this, or it is already saved.';
      case 413:
        return ErrorInfo(
          reason: 'The file or the text is too big.',
          solution: 'Send a smaller file or less text.',
          raw: message,
        );
      case 429:
        reason = 'Too many tries in a short time.';
      case 502:
      case 503:
        return ErrorInfo(
          reason: 'The server is starting or is switched off for a moment.',
          solution: 'Wait 1 minute and try again.',
          raw: message,
        );
      default:
        if (status >= 500) return _serverProblem(message);
        reason = 'The server did not accept the details.';
    }
    return ErrorInfo(
      reason: reason,
      solution: _solutionForStatus(status),
      raw: message,
    );
  }

  // ==========================================================
  // Text helpers
  // ==========================================================

  /// "fetching students." becomes "load students".
  static String _plainAction(String text) {
    const verbs = {
      'fetching': 'load',
      'fetch': 'load',
      'retrieving': 'load',
      'retrieve': 'load',
      'loading': 'load',
      'updating': 'update',
      'saving': 'save',
      'creating': 'create',
      'deleting': 'delete',
      'adding': 'add',
      'changing': 'change',
      'checking': 'check',
      'generating': 'make',
      'generate': 'make',
    };
    return text
        .replaceAllMapped(
          RegExp(r'\b[a-z]+\b', caseSensitive: false),
          (m) => verbs[m[0]!.toLowerCase()] ?? m[0]!,
        )
        .replaceFirst(RegExp(r'[.]$'), '');
  }

  static final RegExp _failedTo = RegExp(
    r'^(failed to|unable to|could not|cannot|can not|server error while)\s+',
    caseSensitive: false,
  );

  /// Messages that are an instruction already, such as "Select a slot".
  static final RegExp _tellsWhatToDo = RegExp(
    r'^(please|select|enter|choose|type|pick|fill|add|provide|complete(?! and)|set|load|use|turn|check|log)\b',
    caseSensitive: false,
  );

  static final RegExp _technical = RegExp(
    r"exception|stack ?trace|null check|null value|type '|subtype|syntax|"
    r'\bsql\b|relation "|column |constraint|duplicate key|violates|econn|'
    r'enotfound|etimedout|eai_again|undefined|\bnan\b|<!doctype|<html|<pre|[{}]|'
    r'[a-z]_[a-z]|https?://|\bdio\b|socket|nosuchmethod|rangeerror|'
    r'is not a function|cannot read|instance of|errno|status code',
    caseSensitive: false,
  );

  /// Names out of the code, such as "facultyId".
  static final RegExp _codeName = RegExp(r'\b[a-z]+[A-Z][a-z]*\b');

  static bool _isTechnical(String text) =>
      text.length > 220 ||
      _technical.hasMatch(text) ||
      _codeName.hasMatch(text);

  static String _clean(String text) {
    var result = text.trim();
    final lead = RegExp(
      r'^(exception|error|_?\w*exception|_?\w*error):\s*',
      caseSensitive: false,
    );
    while (lead.hasMatch(result)) {
      result = result.replaceFirst(lead, '').trim();
    }
    return result == 'null' ? '' : result;
  }

  /// First letter big, full stop at the end.
  static String _sentence(String text) {
    final clean = _clean(text);
    if (clean.isEmpty) return clean;
    final start = clean[0].toUpperCase() + clean.substring(1);
    return RegExp(r'[.!?]$').hasMatch(start) ? start : '$start.';
  }

  // ==========================================================
  // Known messages. The first match wins, so special ones come first.
  // ==========================================================

  static _Rule? _ruleFor(String text) {
    for (final rule in _rules) {
      if (rule.when.hasMatch(text)) return rule;
    }
    return null;
  }

  static _Rule? _databaseRule(String text) {
    for (final rule in _databaseRules) {
      if (rule.when.hasMatch(text)) return rule;
    }
    return null;
  }

  static final List<_Rule> _databaseRules = [
    _Rule(
      r'duplicate key|already exists',
      'This is already saved, or the number is used by someone else.',
      'Refresh the page and check the list. Use another number if it is new.',
    ),
    _Rule(
      r'foreign key',
      'This belongs to another record that is missing or still in use.',
      'Refresh the page, choose again from the lists and try again.',
    ),
    _Rule(
      r'violates|invalid input|out of range|too long|null value|check constraint',
      'One of the details is empty or not allowed.',
      'Check every box and try again.',
    ),
  ];

  static final List<_Rule> _rules = [
    _Rule(
      r'invalid .*response|unexpected answer|was not returned|did not return',
      'The app got an answer it could not read.',
      'Try again. If it comes again, install the newest app or send a '
          'screenshot to the admin.',
    ),

    // ---------------- Login and password ----------------
    _Rule(
      r'too many wrong passwords',
      'Too many wrong passwords.',
      'Wait 15 minutes, then log in with the right password.',
    ),
    _Rule(
      r'current password is not correct',
      'The current password is wrong.',
      'Type the password you use now to log in.',
    ),
    _Rule(
      r'invalid credentials|invalid (student |faculty )?id or password|(id or )?password is (wrong|incorrect)',
      'The ID or the password is wrong.',
      'Check both and type them again. If you forgot the password, ask the admin.',
    ),
    _Rule(
      r'log ?in (to genie campus )?again|not logged in|student id is missing',
      'Your login has ended.',
      'Log out, then log in again.',
    ),
    _Rule(
      r'^login failed',
      'The login did not work.',
      'Check your ID, your password and the internet, then try again.',
    ),
    _Rule(
      r'account type is not supported|only student accounts',
      'This ID cannot be used in this app.',
      'Log in with your student, teacher or admin ID.',
    ),
    _Rule(
      r'change this admin password',
      'The admin password cannot be changed here.',
      'Open Change Password in your profile.',
    ),
    _Rule(
      r'6-character password|password must',
      null,
      'Type a longer password and save again.',
    ),

    // ---------------- Edit requests ----------------
    _Rule(
      r'only for completed|for completed or returned|must be completed/returned',
      'The test is not finished yet.',
      'Mark the test as completed first, then try again.',
    ),
    _Rule(
      r'changed after|marks changed after|attendance changed after',
      'This was changed after you sent the request.',
      'Refresh the page and send a new edit request.',
    ),
    _Rule(
      r'already (have a )?pending|pending or approved|already have a pending',
      'A request for this is already sent.',
      'Wait for the admin to answer. If it is approved, refresh the page and save the change.',
    ),
    _Rule(
      r'(must|needs?|to) (request|obtain|receive|get)\b.*approval|approval is required|no approved edit|no active overall edit|approval before',
      'The admin has not approved this change yet.',
      'Send an edit request. Save again after the admin approves it.',
    ),
    _Rule(
      r'(pending )?edit request not found|^request not found',
      'This request is not there any more.',
      'Refresh the page. Another admin may have answered it.',
    ),
    _Rule(
      r'rejection reason|reason is required',
      'The reason is empty.',
      'Type a reason and try again.',
    ),

    // ---------------- Admission ----------------
    _Rule(
      r'admission session (expired|changed)|admission session token|admission draft is required',
      'The admission page was open too long, or another admin opened it.',
      'Close this page, open the enquiry again and save.',
    ),
    _Rule(
      r'another admin is currently|no longer yours to cancel|processed by another admin',
      'Another admin is working on this enquiry now.',
      'Wait some minutes, refresh the list and try again.',
    ),
    _Rule(
      r'already admitted|already enrolled',
      'This enquiry is already admitted.',
      'Look for the student in the student list.',
    ),
    _Rule(
      r'use the admission workflow',
      'An enquiry cannot be set to Admitted by hand.',
      'Open the enquiry and use Accept & Enrol.',
    ),
    _Rule(
      r'admissions is not answering',
      'The Admissions server does not answer.',
      'Wait 1 minute and try again.',
    ),
    _Rule(
      r'admissions (dashboard|login)',
      'The Admissions page is not ready on the server.',
      'Send a screenshot to the admin.',
    ),

    // ---------------- Test registration ----------------
    _Rule(
      r'no registered (test batch )?students',
      'No student has registered for this test.',
      'Choose another test or date, or ask the students to register first.',
    ),
    _Rule(
      r'no students found for the selected academic year',
      'There is no student in this academic year.',
      'Choose another academic year.',
    ),
    _Rule(
      r'no saved marks are available',
      'No marks are saved for this academic year.',
      'Choose another academic year, or save the marks first.',
    ),
    _Rule(
      r'^no \w+ available to export',
      'The list is empty.',
      'Clear the search and the filters, then export again.',
    ),
    _Rule(
      r'no (eligible )?students (were )?(found|match)|no eligible',
      'No student fits this test code.',
      'Check the class, board and subject in the test code.',
    ),
    _Rule(
      r'slot is already booked|registered for a test (in this slot|on this date)|registered on this day',
      'There is already a test on this date or in this slot.',
      'Pick another date or another time slot.',
    ),
    _Rule(
      r'on every available date',
      'You already have a test on every open date.',
      'Ask your teacher for another date.',
    ),
    _Rule(
      r'no valid (test slots|writing dates)',
      'No date or time slot is open for this test.',
      'Choose another test, or ask the admin for more dates.',
    ),
    _Rule(
      r'unsupported slot duration',
      'The time of this test is not set right.',
      'Ask the admin to check the minutes of this test.',
    ),
    _Rule(
      r'already registered',
      'You are already registered for this test.',
      'You do not need to register again. Refresh the page to see it.',
    ),
    _Rule(
      r'at least 3 days',
      'The test date is too near.',
      'Pick a date that is 3 or more days from today.',
    ),
    _Rule(
      r'registration for this test opens on',
      null,
      'Come back on that day and register.',
    ),
    _Rule(
      r'registration for this test closed on|no test date is left',
      null,
      'Choose another test, or ask the admin to open it again.',
    ),
    _Rule(
      r'registration (period )?(is closed|has ended|is not available)|no longer available for registration',
      'Registration for this test is closed.',
      'Choose another test, or ask the admin to open it again.',
    ),
    _Rule(
      r'writing date (must be|is) (between|outside)|outside the allowed range|within the mathematics test date range',
      'This date is not allowed for this test.',
      'Pick a date between the opening date and the last test date.',
    ),
    _Rule(
      r'slot does not match|invalid (test batch )?slot|sunday writing dates',
      'This time slot does not fit this test.',
      'Pick a time slot from the list.',
    ),
    _Rule(
      r"not assigned to the student|not available for your class|does not belong to the student|not enrolled|not registered for the test subject|not opted|not eligible|not valid for this student",
      "This test is not for this student's class, board or subject.",
      "Choose another test. If this is wrong, ask the admin to check the student's class, board, subject and test series.",
    ),

    // ---------------- Marks and attendance ----------------
    _Rule(
      r'marks are not available for entry',
      'Marks cannot be entered for this test now.',
      'Ask the admin to turn on mark entry for this test.',
    ),
    _Rule(
      r'already submitted|finalized|mark already exists',
      'Marks are already saved for this test.',
      'To change them, send an edit request to the admin.',
    ),
    _Rule(
      r'cannot be greater than total marks|cannot exceed the test maximum|within the test total|marks must be between|between 0 and (the )?total',
      'The marks are more than the total marks.',
      'Type marks from 0 up to the total, or A for absent.',
    ),
    _Rule(
      r'invalid marks|leading zeros|valid number, or a|^(obtained )?marks are required',
      'Some marks are empty or not a number.',
      'Type a number for the student, or A for absent.',
    ),
    _Rule(
      r'attendance already|already marked',
      'Attendance is already saved for this date.',
      'Refresh the page. To change it, edit it or send an edit request to the admin.',
    ),
    _Rule(
      r'invalid attendance (status|mode)|present or absent|present/absent',
      'Attendance is not chosen for every student.',
      'Choose Present or Absent for every student, then save.',
    ),
    _Rule(
      r'no marks records|marks? record|batch mark not found',
      'These marks were not found.',
      'Refresh the page. Someone may have changed or deleted them.',
    ),
    _Rule(
      r'^(?!.*to save).*attendance record',
      'This attendance is not there any more.',
      'Refresh the page and check the date, class and subject.',
    ),

    // ---------------- Already used ----------------
    _Rule(
      r'test code already|unique test code|already taken',
      'This test code is already used.',
      'Type a different test code.',
    ),
    _Rule(
      r'another unique student field|duplicate (student|test batch)',
      'The roll number, phone or email is already used by another student.',
      'Check these three and change the one that is the same.',
    ),
    _Rule(
      r'generated .*roll number already|could not allocate',
      'This roll number was taken a moment ago.',
      'Save again. The app gives the next number.',
    ),
    _Rule(
      r'roll number already exists',
      'This roll number is already used.',
      'Type a different roll number.',
    ),
    _Rule(
      r'faculty id already|duplicate faculty',
      'This faculty ID, phone or email is already used.',
      'Check the staff list and use a different one.',
    ),
    _Rule(
      r'email already exists',
      'This email is already used.',
      'Type another email.',
    ),
    _Rule(
      r'chapter (already|number)|chapter already',
      'This chapter or chapter number is already used or not right.',
      'Check the chapter list and type another number.',
    ),

    // ---------------- Form boxes ----------------
    _Rule(
      r'complete all required fields',
      'Some boxes are empty.',
      'Fill in every box with a *, then save again.',
    ),
    _Rule(
      r'no valid update data|no .*changes to save|no new .*to save|no marks have been changed',
      'Nothing was changed.',
      'Change something first, then save.',
    ),
    _Rule(
      r'at least one subject|no matching subject',
      'No subject is chosen.',
      'Choose Maths, Physics or both.',
    ),
    _Rule(
      r'(invalid|valid|select|choose).* test series$|(invalid|required).* test series( |\b)',
      'The test series is not chosen or not right.',
      'Choose the test series again from the list.',
    ),
    _Rule(
      r'invalid .*roll number|ia prefix|existing ia student',
      'The roll number is not right.',
      'Type it like 26IA001. For Test Batch type it like 26IAT001.',
    ),
    _Rule(
      r'primary and secondary contact|different 10-digit',
      'Both phone numbers are the same.',
      'Type two different phone numbers.',
    ),
    _Rule(
      r'10 digits|10-digit|secondary contact is required',
      'The phone number is not right.',
      'Type exactly 10 numbers, without +91 and without spaces.',
    ),
    _Rule(
      r'valid email',
      'The email is not right.',
      'Type it like name@gmail.com.',
    ),
    _Rule(
      r'date of birth|between 12 and 19',
      'The date of birth is not right.',
      'Pick the right date of birth. The student must be 12 to 19 years old.',
    ),
    _Rule(
      r'^(?!select|load|class\b|.*\bbatch\b).*academic year',
      'The academic year is not right.',
      'Type two years that follow each other, for example 2026 and 2027.',
    ),
    _Rule(
      r'paid amount cannot|invalid fee|fee values',
      'The fee amount is not right.',
      'Type only numbers. Paid cannot be more than the total fee.',
    ),
    _Rule(
      r'reminder for a paid fee',
      'This fee is already paid.',
      'You do not need a reminder.',
    ),
    _Rule(
      r'registration (must end|close date)|close date (cannot|must)|must end before|writing close date after',
      'The dates are in the wrong order.',
      'Registration opens first, then it closes, then comes the test and the last writing date.',
    ),
    _Rule(
      r'invalid test code|test code format|test code details|test code is not valid',
      'The test code is not right.',
      'Start with board, class, subject and marks. Example: C10M40C5 is CBSE, class 10, Maths, 40 marks.',
    ),
    _Rule(
      r'total marks (and duration )?must',
      'Total marks or the time is not right.',
      'Type a number bigger than 0.',
    ),
    _Rule(
      r'grade boundar|passing percentage',
      'The percentage is not right.',
      'Type a number from 0 to 100.',
    ),
    _Rule(
      r'due date is required',
      'The due date is empty.',
      'Pick a due date for this task.',
    ),
    _Rule(
      r'physics does not use',
      'Physics has no test date range.',
      'Leave the test dates empty for Physics.',
    ),
    _Rule(
      r'valid date range|test date range',
      'The Maths test dates are not right.',
      'Pick a start date and an end date.',
    ),

    // ---------------- Permission ----------------
    _Rule(
      r'logged-in account',
      'You are using this account now.',
      'Log in with another admin ID to delete it.',
    ),
    _Rule(
      r'admin account cannot be|protected admin|admin accounts .*protected',
      'An admin account cannot be changed here.',
      'Leave this account as it is.',
    ),
    _Rule(
      r'^(?!failed|could not|unable).*(only (ig\d+|admins?)\b|administrator access|unauthorized|not authorized|permission|access (is )?required|account (was )?not found|valid faculty account)',
      'You do not have permission for this.',
      'Ask the admin to do this or to give you access.',
    ),

    // ---------------- Not found ----------------
    _Rule(
      r'student (roll number )?(is )?not found|student data not found',
      'This student was not found.',
      'Check the roll number and try again.',
    ),
    _Rule(
      r'faculty not found|faculty list is unavailable|selected faculty is no longer',
      'The staff list or this staff member was not found.',
      'Refresh the page and choose again.',
    ),
    _Rule(
      r'^(posted |test batch )?test (was )?not found',
      'This test was not found.',
      'Check the test code and try again. The test may be changed or deleted.',
    ),
    _Rule(
      r'test not found|no longer exists',
      'This is not there any more.',
      'Refresh the page. It may be changed or deleted.',
    ),
    _Rule(
      r'does not exist',
      null,
      'Refresh the page and choose again from the list.',
      whenTechnical: 'This was not found on the server.',
    ),
    _Rule(
      r'not found',
      null,
      'Refresh the page and try again. It may be changed or deleted.',
      whenTechnical: 'This was not found on the server.',
    ),

    _Rule(
      r'generated pdf is empty',
      'The PDF could not be made.',
      'Refresh the page and export again.',
    ),

    // ---------------- Network words in a text ----------------
    _Rule(
      r'check your (internet|connection)|no internet|could not connect|failed host lookup|connection (refused|reset|closed|error)|network is unreachable|xmlhttprequest',
      'No internet connection, or the server cannot be reached.',
      'Turn on mobile data or Wi-Fi, then try again.',
    ),
    _Rule(
      r'^something went wrong',
      'Something did not work.',
      'Try again. If it comes again, send a screenshot to the admin.',
    ),
    _Rule(
      r'^(server|database) error$|^update failed$|^marks save failed$|not configured in the database',
      'The server had a problem.',
      'Wait 1 minute and try again. If it comes again, send a screenshot to the admin.',
    ),

    // ---------------- Empty boxes (last) ----------------
    _Rule(
      r'^(?!please|select|enter|choose|type|pick|complete).*(\b(is|are|must be) (required|missing)\b|missing required|required fields|all .*fields)',
      null,
      'Fill in every box that is empty, then try again.',
      whenTechnical: 'Some details are empty.',
    ),
    _Rule(
      r'^(?!please|select|enter|choose|type|pick|complete).*\b(in)?valid\b',
      null,
      'Choose or type it again, then try once more.',
      whenTechnical: 'One of the details is not right.',
    ),
  ];
}

class _Rule {
  _Rule(String pattern, this.reason, this.solution, {this.whenTechnical})
      : when = RegExp(pattern, caseSensitive: false);

  final RegExp when;

  /// The reason in simple words, or null to keep the original sentence.
  final String? reason;

  /// Used instead of the original sentence when that one is technical.
  final String? whenTechnical;
  final String solution;

  static final RegExp _rollNumber = RegExp(r'\b\d{2}IAT?\d{3,}\b');

  ErrorInfo apply(String text) {
    var why = reason ??
        (whenTechnical != null && ErrorInfo._isTechnical(text)
            ? whenTechnical!
            : ErrorInfo._sentence(text));
    // Keep the student the message is about.
    final roll = _rollNumber.firstMatch(text)?[0];
    if (roll != null && !why.contains(roll)) why = '$roll: $why';
    return ErrorInfo(reason: why, solution: solution, raw: text);
  }
}
