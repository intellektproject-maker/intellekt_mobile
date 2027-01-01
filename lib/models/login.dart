/// ===========================================================
/// INTELLEKT LOGIN MODEL
/// ===========================================================
///
/// User ID Rules
/// -------------------------------------
/// IA001+   -> Student
/// IG001+   -> Faculty / Admin accounts
///
/// The role returned by the backend is authoritative. The ID
/// prefix is retained only as a backward-compatible fallback for
/// older stored sessions.
/// ===========================================================

class LoginModel {
  final bool success;
  final String? message;
  final String id;
  final String name;
  final String role;
  final String studentType;
  final bool mustResetPassword;

  /// Lets the main admins read Admission Status without a second login.
  /// Empty for everyone else.
  final String admissionToken;

  LoginModel({
    required this.success,
    this.message,
    required this.id,
    required this.name,
    required this.role,
    this.studentType = 'regular',
    required this.mustResetPassword,
    this.admissionToken = '',
  });

  factory LoginModel.fromJson(Map<String, dynamic> json) {
    return LoginModel(
      success: json["success"] ?? false,
      message: json["message"],
      id: json["id"] ?? "",
      name: json["name"] ?? "",
      role: json["role"] ?? "",
      studentType: (json["studentType"] ?? json["student_type"] ?? "regular").toString(),
      mustResetPassword:
          json["mustResetPassword"] ??
          json["must_reset_password"] ??
          false,
      admissionToken:
          (json["admissionToken"] ?? json["admission_token"] ?? "").toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "success": success,
      "message": message,
      "id": id,
      "name": name,
      "role": role,
      "student_type": studentType,
      "must_reset_password": mustResetPassword,
      "admission_token": admissionToken,
    };
  }

  LoginModel withAdmissionToken(String token) =>
      LoginModel.fromJson({...toJson(), "admission_token": token});

  // ==========================================================
  // ROLE HELPERS
  // ==========================================================

  bool get isStudent =>
      role.trim().toLowerCase() == 'student' ||
      id.trim().toUpperCase().startsWith('IAT') ||
      (role.trim().isEmpty && (id.trim().toUpperCase().startsWith('IA') || RegExp(r'^\d{2}IA').hasMatch(id.trim().toUpperCase())));

  bool get isFaculty =>
      role.trim().toLowerCase() == 'faculty' ||
      (role.trim().isEmpty && id.trim().toUpperCase().startsWith('IG'));

  bool get isTestBatchStudent =>
      id.trim().toUpperCase().startsWith('IAT') ||
      (isStudent && studentType.trim().toLowerCase() == 'test_batch');

  bool get isRegularStudent => isStudent && !isTestBatchStudent;

  bool get isAdmin =>
      role.trim().toLowerCase() == 'admin' ||
      const {'IG001', 'IG002'}.contains(id.trim().toUpperCase());
}
