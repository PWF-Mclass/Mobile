import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StudentProfile extends ChangeNotifier {
  StudentProfile._();

  static final StudentProfile instance = StudentProfile._();

  static const _storageKey = 'student_profile';

  String _name = 'Yasmine Shavira';
  String _nisn = '0064892104';
  String _email = '';
  String _className = '7C';
  String _grade = '7';
  String _attendanceNumber = '28';
  String _phoneNumber = '081234567890';
  String _guardianPhone = '081198765432';
  String _guardianName = '';
  String _gender = '';
  String _address = 'Jl. Soekarno Hatta';
  String? _avatarUrl;
  Uint8List? _photoBytes;

  String get name => _name;
  String get nisn => _nisn;
  String get email => _email;
  String get className => _className;
  String get grade => _grade;
  String get attendanceNumber => _attendanceNumber;
  String get phoneNumber => _phoneNumber;
  String get guardianPhone => _guardianPhone;
  String get guardianName => _guardianName;
  String get gender => _gender;
  String get genderLabel {
    switch (_gender.toUpperCase()) {
      case 'L':
        return 'Laki-laki';
      case 'P':
        return 'Perempuan';
      default:
        return '-';
    }
  }
  String get address => _address;
  String? get avatarUrl => _avatarUrl;
  Uint8List? get photoBytes => _photoBytes;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final storedProfile = preferences.getString(_storageKey);
    if (storedProfile == null) return;

    final data = jsonDecode(storedProfile) as Map<String, dynamic>;
    _name = data['name'] as String? ?? _name;
    _nisn = data['nisn'] as String? ?? _nisn;
    _email = data['email'] as String? ?? _email;
    _className = data['className'] as String? ?? _className;
    _grade = data['grade'] as String? ?? _grade;
    _attendanceNumber =
        data['attendanceNumber'] as String? ?? _attendanceNumber;
    _phoneNumber = data['phoneNumber'] as String? ?? _phoneNumber;
    _guardianPhone = data['guardianPhone'] as String? ?? _guardianPhone;
    _guardianName = data['guardianName'] as String? ?? _guardianName;
    _gender = data['gender'] as String? ?? _gender;
    _address = data['address'] as String? ?? _address;
    _avatarUrl = data['avatarUrl'] as String? ?? _avatarUrl;
    final encodedPhoto = data['photo'] as String?;
    _photoBytes = encodedPhoto == null ? null : base64Decode(encodedPhoto);
  }

  /// Sinkronisasi data profil siswa dari respons API (`/api/auth/mobile/login`, `/api/auth/me`, atau `/api/me/profile`).
  Future<void> applyFromApi(Map<String, dynamic> payload) async {
    final studentMap = payload['student'] is Map<String, dynamic>
        ? payload['student'] as Map<String, dynamic>
        : payload;
    final classMap = payload['class'] is Map<String, dynamic>
        ? payload['class'] as Map<String, dynamic>
        : (studentMap['class'] is Map<String, dynamic>
              ? studentMap['class'] as Map<String, dynamic>
              : null);

    final rawName =
        (studentMap['full_name'] ?? payload['full_name'] ?? payload['name'])
            ?.toString()
            .trim();
    if (rawName != null && rawName.isNotEmpty) {
      _name = rawName;
    }

    final rawNisn =
        (studentMap['nisn'] ?? payload['nisn'])?.toString().trim();
    if (rawNisn != null && rawNisn.isNotEmpty) {
      _nisn = rawNisn;
    }

    final rawEmail = payload['email']?.toString().trim();
    if (rawEmail != null && rawEmail.isNotEmpty) {
      _email = rawEmail;
    }

    final rawClassName =
        (classMap?['name'] ?? studentMap['class_name'])?.toString().trim();
    if (rawClassName != null && rawClassName.isNotEmpty) {
      _className = rawClassName;
    }

    final rawGrade =
        (classMap?['grade_level'] ?? studentMap['grade_level'])?.toString();
    if (rawGrade != null && rawGrade.isNotEmpty) {
      _grade = rawGrade;
    } else if (_className.isNotEmpty) {
      final match = RegExp(r'[789]').firstMatch(_className);
      if (match != null) {
        _grade = match.group(0)!;
      }
    }

    final rawAttendanceNum = (studentMap['attendance_number'] ??
            studentMap['absence_number'] ??
            payload['attendance_number'] ??
            payload['absence_number'])
        ?.toString();
    if (rawAttendanceNum != null && rawAttendanceNum.isNotEmpty) {
      _attendanceNumber = rawAttendanceNum;
    }

    final rawPhone = (studentMap['whatsapp_number'] ??
            studentMap['phone'] ??
            payload['phone'] ??
            payload['whatsapp_number'])
        ?.toString()
        .trim();
    if (rawPhone != null && rawPhone.isNotEmpty) {
      _phoneNumber = rawPhone;
    }

    final rawGuardianPhone = (studentMap['parent_phone'] ??
            studentMap['guardian_phone'] ??
            payload['parent_phone'] ??
            payload['guardian_phone'])
        ?.toString()
        .trim();
    if (rawGuardianPhone != null && rawGuardianPhone.isNotEmpty) {
      _guardianPhone = rawGuardianPhone;
    }

    final rawGuardianName =
        (studentMap['guardian_name'] ?? payload['guardian_name'])
            ?.toString()
            .trim();
    if (rawGuardianName != null && rawGuardianName.isNotEmpty) {
      _guardianName = rawGuardianName;
    }

    final rawGender =
        (studentMap['gender'] ?? payload['gender'])?.toString().trim();
    if (rawGender != null && rawGender.isNotEmpty) {
      _gender = rawGender;
    }

    final rawAddress =
        (studentMap['address'] ?? payload['address'])?.toString().trim();
    if (rawAddress != null && rawAddress.isNotEmpty) {
      _address = rawAddress;
    }

    if (payload.containsKey('avatar_url') || payload.containsKey('photo_url')) {
      _avatarUrl =
          (payload['avatar_url'] ?? payload['photo_url'])?.toString();
    }

    await _persist();
    notifyListeners();
  }

  Future<void> saveDetails({
    required String grade,
    required String attendanceNumber,
    required String phoneNumber,
    required String guardianPhone,
    required String address,
  }) async {
    final updated = _profileJson(
      grade: grade,
      attendanceNumber: attendanceNumber,
      phoneNumber: phoneNumber,
      guardianPhone: guardianPhone,
      address: address,
    );
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setString(_storageKey, jsonEncode(updated))) {
      throw Exception('Data profil gagal disimpan.');
    }

    _grade = grade;
    _attendanceNumber = attendanceNumber;
    _phoneNumber = phoneNumber;
    _guardianPhone = guardianPhone;
    _address = address;
    notifyListeners();
  }

  Future<void> savePhoto(Uint8List photoBytes, {String? avatarUrl}) async {
    final updated = _profileJson(
      photo: base64Encode(photoBytes),
      avatarUrl: avatarUrl ?? _avatarUrl,
    );
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setString(_storageKey, jsonEncode(updated))) {
      throw Exception('Foto profil gagal disimpan.');
    }

    _photoBytes = photoBytes;
    if (avatarUrl != null) {
      _avatarUrl = avatarUrl;
    }
    notifyListeners();
  }

  Future<void> clearPhoto() async {
    _photoBytes = null;
    _avatarUrl = null;
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_storageKey, jsonEncode(_profileJson()));
  }

  Map<String, Object?> _profileJson({
    String? name,
    String? nisn,
    String? email,
    String? className,
    String? grade,
    String? attendanceNumber,
    String? phoneNumber,
    String? guardianPhone,
    String? guardianName,
    String? gender,
    String? address,
    String? avatarUrl,
    String? photo,
  }) {
    return {
      'name': name ?? _name,
      'nisn': nisn ?? _nisn,
      'email': email ?? _email,
      'className': className ?? _className,
      'grade': grade ?? _grade,
      'attendanceNumber': attendanceNumber ?? _attendanceNumber,
      'phoneNumber': phoneNumber ?? _phoneNumber,
      'guardianPhone': guardianPhone ?? _guardianPhone,
      'guardianName': guardianName ?? _guardianName,
      'gender': gender ?? _gender,
      'address': address ?? _address,
      'avatarUrl': avatarUrl ?? _avatarUrl,
      'photo':
          photo ?? (_photoBytes == null ? null : base64Encode(_photoBytes!)),
    };
  }
}
