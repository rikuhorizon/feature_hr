// Global State for HR System
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ====================================================
// Client สำหรับเรียกใช้งาน Supabase
// ====================================================
final supabase = Supabase.instance.client;

// ====================================================
// ตัวแปรส่วนกลางสำหรับเก็บข้อมูลผู้ใช้งานจริง (Global User State)
// ====================================================
Map<String, dynamic> appUserData = {
  'employeeId': '',
  'title': '',
  'titleEn': '',
  'firstName': '',
  'lastName': '',
  'firstNameEn': '',
  'lastNameEn': '',
  'nationality': 'ไทย',
  'idCardOrPassport': '',
  'birthDate': '',
  'age': '',
  'workStartDate': '',
  'workYears': 0,
  'workMonths': 0,
  'phone': '',
  'email': '',
  'address': '',
  'registeredAddress': '',
  'contactAddress': '',
  'position': 'อาจารย์',
  'positions': ['อาจารย์'],
  'faculty': 'คณะศิลปศาสตร์และวิทยาศาสตร์',
  'department': 'สาขาวิชาวิทยาการคอมพิวเตอร์',
  'type': 'ข้าราชการ',
  'academicTrack': 'สอน',
  'role': 'อาจารย์',
  'roles': ['อาจารย์'],
  'profileImage1Bytes': null,
  'profileImage2Bytes': null,
  'profileImage1Url': '',
  'profileImage2Url': '',
  'contractFileUrl': '',
  'contractFileName': '',
  'contracts': [],
  'cvFileUrl': '',
  'cvFileName': '',
  'portfolio_data': {},
  'isActive': true,
};

// ====================================================
// สถิติวันลาของผู้ใช้งาน (Global Leave Stats)
// ====================================================
Map<String, dynamic> appLeaveStats = {
  'sick_count': 0,
  'sick_days': 0,
  'personal_count': 0,
  'personal_days': 0,
  'vacation_accumulated': 0,
  'vacation_quota': 10,
  'vacation_max_total': 20,
  'vacation_used': 0,
};

// ====================================================
// รายการคำขอลาและไปราชการทั้งหมด (Local Cache)
// ====================================================
List<Map<String, dynamic>> globalLeaveRequests = [];

// ====================================================
// ฟังก์ชันคำนวณอายุงานและสิทธิวันลาพักผ่อนตามระเบียบราชการ
// ====================================================
// กฎระเบียบ:
// 1. อายุงานน้อยกว่า 10 ปี: สิทธิลาพักผ่อนประจำปี 10 วันทำการ | สะสมรวมได้ไม่เกิน 20 วันทำการ
// 2. อายุงานตั้งแต่ 10 ปีขึ้นไป (เช่น 10 ปี 1 วัน หรือ 10 ปี 1 เดือน): สิทธิลาพักผ่อนประจำปี 20 วันทำการ | สะสมรวมได้ไม่เกิน 30 วันทำการ

DateTime? parseWorkDate(dynamic rawDate) {
  if (rawDate == null) return null;
  if (rawDate is DateTime) return rawDate;
  final str = rawDate.toString().trim();
  if (str.isEmpty) return null;

  // รองรับรูปแบบ ISO 'YYYY-MM-DD'
  final isoParsed = DateTime.tryParse(str);
  if (isoParsed != null) {
    int y = isoParsed.year;
    if (y > 2400) y -= 543;
    return DateTime(y, isoParsed.month, isoParsed.day);
  }

  // รองรับรูปแบบ 'D/M/YYYY'
  if (str.contains('/')) {
    try {
      final parts = str.split('/');
      if (parts.length == 3) {
        final d = int.parse(parts[0]);
        final m = int.parse(parts[1]);
        int y = int.parse(parts[2]);
        if (y > 2400) y -= 543;
        return DateTime(y, m, d);
      }
    } catch (_) {}
  }
  return null;
}

Map<String, int> calculateWorkDuration(dynamic workStartDate, {int fallbackYears = 0, int fallbackMonths = 0}) {
  final startDt = parseWorkDate(workStartDate);
  if (startDt == null) {
    return {'years': fallbackYears, 'months': fallbackMonths, 'days': 0};
  }

  final now = DateTime.now();
  if (startDt.isAfter(now)) {
    return {'years': 0, 'months': 0, 'days': 0};
  }

  int years = now.year - startDt.year;
  int months = now.month - startDt.month;
  int days = now.day - startDt.day;

  if (days < 0) {
    months--;
    final prevMonth = DateTime(now.year, now.month, 0);
    days += prevMonth.day;
  }
  if (months < 0) {
    years--;
    months += 12;
  }

  return {
    'years': years < 0 ? 0 : years,
    'months': months < 0 ? 0 : months,
    'days': days < 0 ? 0 : days,
  };
}

bool isOverTenYearsService({dynamic workStartDate, int workYears = 0, int workMonths = 0}) {
  final startDt = parseWorkDate(workStartDate);
  if (startDt != null) {
    final dur = calculateWorkDuration(startDt);
    final y = dur['years'] ?? 0;
    final m = dur['months'] ?? 0;
    final d = dur['days'] ?? 0;
    // อายุงานตั้งแต่ 10 ปีขึ้นไป (หรือเกิน 10 ปี เช่น 10 ปี 1 เดือน)
    return y > 10 || (y == 10 && (m > 0 || d >= 0));
  }
  return workYears > 10 || (workYears == 10 && workMonths >= 0 && workYears >= 10);
}

Map<String, int> calculateVacationEntitlement({
  dynamic workStartDate,
  int workYears = 0,
  int workMonths = 0,
}) {
  final overTen = isOverTenYearsService(
    workStartDate: workStartDate,
    workYears: workYears,
    workMonths: workMonths,
  );
  if (overTen) {
    return {
      'quota': 20,
      'maxTotal': 30,
    };
  }
  return {
    'quota': 10,
    'maxTotal': 20,
  };
}

String formatWorkDurationText({dynamic workStartDate, int workYears = 0, int workMonths = 0}) {
  final dur = calculateWorkDuration(
    workStartDate,
    fallbackYears: workYears,
    fallbackMonths: workMonths,
  );
  final y = dur['years'] ?? 0;
  final m = dur['months'] ?? 0;
  if (y == 0 && m == 0 && (workStartDate == null || workStartDate.toString().trim().isEmpty)) {
    return 'ยังไม่ระบุ';
  }
  return '$y ปี $m เดือน';
}

// ====================================================
// ฟังก์ชันจัดลำดับความสำคัญของตำแหน่ง และรูปแบบคำสังกัดในเอกสารราชการ
// ====================================================
int _getPositionPriorityScore(String pos) {
  final p = pos.trim();
  if (p.contains('คณบดี') && !p.contains('รอง') && !p.contains('ผู้ช่วย') && !p.contains('สำนักงาน')) return 100;
  if (p.contains('รองคณบดี')) return 90;
  if (p.contains('ผู้ช่วยคณบดี')) return 80;
  if (p.contains('ประธานสาขา')) return 70;
  if (p.contains('หัวหน้าสำนักงาน')) return 65;
  if (p.contains('ศาสตราจารย์') && !p.contains('รอง') && !p.contains('ผู้ช่วย')) return 60;
  if (p.contains('รองศาสตราจารย์')) return 50;
  if (p.contains('ผู้ช่วยศาสตราจารย์')) return 40;
  if (p.contains('อาจารย์')) return 30;
  if (p.isNotEmpty) return 20;
  return 0;
}

String getHighestPosition(dynamic rawPosition, [dynamic rawPositionsList]) {
  final List<String> candidates = [];

  if (rawPositionsList is List) {
    for (final item in rawPositionsList) {
      final s = item.toString().trim();
      if (s.isNotEmpty && s.toLowerCase() != 'admin') {
        candidates.add(s);
      }
    }
  }

  if (rawPosition != null) {
    final parts = rawPosition.toString().split(',');
    for (final part in parts) {
      final s = part.trim();
      if (s.isNotEmpty && s.toLowerCase() != 'admin' && !candidates.contains(s)) {
        candidates.add(s);
      }
    }
  }

  if (candidates.isEmpty) return 'อาจารย์';
  candidates.sort((a, b) => _getPositionPriorityScore(b).compareTo(_getPositionPriorityScore(a)));
  return candidates.first;
}

String formatDepartmentAffiliation(String position, String department, String faculty) {
  final pos = getHighestPosition(position);
  final dept = department.trim();
  final fac = faculty.trim().isNotEmpty ? faculty.trim() : 'คณะศิลปศาสตร์และวิทยาศาสตร์';

  if (pos.contains('คณบดี') && !pos.contains('หัวหน้าสำนักงาน')) {
    return '$pos$fac';
  }
  if (pos.contains('ประธานสาขา')) {
    if (dept.isNotEmpty && !dept.contains('สำนักงานคณบดี')) {
      return 'ประธาน$dept $fac';
    }
    return '$pos $fac';
  }
  if (dept.isNotEmpty && !dept.contains('สำนักงานคณบดี')) {
    return 'ตำแหน่ง $pos ประจำ$dept $fac';
  }
  return 'ตำแหน่ง $pos สังกัด$fac';
}

// ====================================================
// คลาสเชื่อมต่อฐานข้อมูลและ Storage บน Supabase (SupabaseDataService)
// ====================================================
class SupabaseDataService {
  static Future<void> fetchUserProfile(String identifier) async {
    try {
      final cleanId = identifier.trim();
      if (cleanId.isEmpty) return;

      Map<String, dynamic>? data;
      if (cleanId.contains('@')) {
        data = await supabase
            .from('profiles')
            .select()
            .ilike('email', cleanId)
            .maybeSingle();
      } else {
        data = await supabase
            .from('profiles')
            .select()
            .eq('id', cleanId)
            .maybeSingle();
      }

      if (data != null) {
        final empId = (data['id'] ?? cleanId).toString();
        final rawWorkDate = (data['work_start_date'] ?? data['workStartDate'] ?? '').toString();
        final fallbackY = int.tryParse((data['work_years'] ?? data['workYears'] ?? 0).toString()) ?? 0;
        final fallbackM = int.tryParse((data['work_months'] ?? data['workMonths'] ?? 0).toString()) ?? 0;

        final dur = calculateWorkDuration(rawWorkDate, fallbackYears: fallbackY, fallbackMonths: fallbackM);
        final workYears = dur['years'] ?? 0;
        final workMonths = dur['months'] ?? 0;
        final entitlement = calculateVacationEntitlement(
          workStartDate: rawWorkDate,
          workYears: workYears,
          workMonths: workMonths,
        );

        List<String> posList = [];
        if (data['positions'] is List && (data['positions'] as List).isNotEmpty) {
          posList = (data['positions'] as List).map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
        } else if ((data['position'] ?? '').toString().trim().isNotEmpty) {
          posList = data['position'].toString().split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        }
        if (posList.isEmpty) posList = ['อาจารย์'];

        List<String> roleList = [];
        if (data['roles'] is List && (data['roles'] as List).isNotEmpty) {
          roleList = (data['roles'] as List).map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
        } else if ((data['role'] ?? '').toString().trim().isNotEmpty) {
          roleList = [data['role'].toString().trim()];
        }
        if (roleList.isEmpty) roleList = ['อาจารย์'];

        appUserData = {
          'employeeId': empId,
          'id': empId,
          'title': data['title'] ?? 'อาจารย์',
          'titleEn': data['title_en'] ?? 'Lect.',
          'firstName': data['first_name'] ?? '',
          'lastName': data['last_name'] ?? '',
          'firstNameEn': data['first_name_en'] ?? '',
          'lastNameEn': data['last_name_en'] ?? '',
          'nationality': data['nationality'] ?? 'ไทย',
          'idCardOrPassport': data['id_card_or_passport'] ?? '',
          'birthDate': data['birth_date'] ?? '',
          'age': (data['age'] ?? '').toString(),
          'workStartDate': rawWorkDate,
          'workYears': workYears,
          'workMonths': workMonths,
          'phone': data['phone'] ?? '',
          'email': data['email'] ?? '',
          'address': data['address'] ?? '',
          'registeredAddress': data['registered_address'] ?? data['address'] ?? '',
          'contactAddress': data['contact_address'] ?? data['address'] ?? '',
          'position': data['position'] ?? posList.join(', '),
          'positions': posList,
          'faculty': data['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์',
          'department': data['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์',
          'type': data['type'] ?? 'ข้าราชการ',
          'academicTrack': data['academic_track'] ?? 'สอน',
          'role': data['role'] ?? roleList.first,
          'roles': roleList,
          'profileImage1Bytes': null,
          'profileImage2Bytes': null,
          'profileImage1Url': data['profile_image1_url'] ?? '',
          'profileImage2Url': data['profile_image2_url'] ?? '',
          'contractFileUrl': data['contract_file_url'] ?? '',
          'contractFileName': data['contract_file_name'] ?? '',
          'contracts': data['contracts'] ?? [],
          'cvFileUrl': data['cv_file_url'] ?? '',
          'cvFileName': data['cv_file_name'] ?? '',
          'portfolio_data': data['portfolio_data'] ?? {},
          'isActive': data['is_active'] != false,
          'is_active': data['is_active'] != false,
        };

        final statsRes = await supabase
            .from('leave_stats')
            .select()
            .eq('user_id', empId)
            .maybeSingle();

        final int expectedQuota = entitlement['quota'] ?? 10;
        final int maxTotal = entitlement['maxTotal'] ?? 20;

        if (statsRes != null) {
          int dbAccum = int.tryParse((statsRes['vacation_accumulated'] ?? 0).toString()) ?? 0;
          int dbQuota = int.tryParse((statsRes['vacation_quota'] ?? expectedQuota).toString()) ?? expectedQuota;

          // ปรับโควตาประจำปีตามอายุงานจริง (10 วัน หรือ 20 วัน) และจำกัดวันลาสะสมรวมไม่ให้เกินเพดาน (20 หรือ 30 วัน)
          if (expectedQuota == 20 && dbQuota < 20) {
            dbQuota = 20;
          }
          if (dbAccum + dbQuota > maxTotal) {
            dbAccum = (maxTotal - dbQuota).clamp(0, maxTotal);
          }

          appLeaveStats = {
            'sick_count': int.tryParse((statsRes['sick_count'] ?? 0).toString()) ?? 0,
            'sick_days': int.tryParse((statsRes['sick_days'] ?? 0).toString()) ?? 0,
            'personal_count': int.tryParse((statsRes['personal_count'] ?? 0).toString()) ?? 0,
            'personal_days': int.tryParse((statsRes['personal_days'] ?? 0).toString()) ?? 0,
            'vacation_accumulated': dbAccum,
            'vacation_quota': dbQuota,
            'vacation_max_total': maxTotal,
            'vacation_used': int.tryParse((statsRes['vacation_used'] ?? 0).toString()) ?? 0,
          };
        } else {
          appLeaveStats = {
            'sick_count': 0,
            'sick_days': 0,
            'personal_count': 0,
            'personal_days': 0,
            'vacation_accumulated': 0,
            'vacation_quota': expectedQuota,
            'vacation_max_total': maxTotal,
            'vacation_used': 0,
          };
        }
      }
    } catch (e) {
      debugPrint('Error in fetchUserProfile: $e');
    }
  }

  static Future<void> fetchAllLeaveRequests() async {
    try {
      final res = await supabase
          .from('leave_requests')
          .select()
          .order('created_at', ascending: false);

      final List<Map<String, dynamic>> mapped = [];
      for (final r in res) {
        final item = Map<String, dynamic>.from(r);
        item['fullName'] = item['full_name'] ?? item['fullName'] ?? '';
        item['start'] = item['start_date'] ?? item['start'] ?? '';
        item['end'] = item['end_date'] ?? item['end'] ?? '';
        item['currentStage'] = item['current_stage'] ?? item['currentStage'] ?? 0;
        item['isVacation'] = item['is_vacation'] ?? item['isVacation'] ?? false;
        item['isTrip'] = item['is_trip'] ?? item['isTrip'] ?? false;
        item['isExpenseClaim'] = item['is_expense_claim'] ?? item['isExpenseClaim'] ?? false;
        item['licensePlate'] = item['license_plate'] ?? item['licensePlate'] ?? '';
        item['expenseItems'] = item['expense_items'] ?? item['expenseItems'] ?? [];
        item['totalExpense'] = item['total_expense'] ?? item['totalExpense'] ?? 0;
        item['routeMapUrl'] = item['route_map_url'] ?? item['routeMapUrl'] ?? '';
        item['refDocumentTitle'] = item['ref_document_title'] ?? item['refDocumentTitle'] ?? '';
        item['distanceKm'] = item['distance_km'] ?? item['distanceKm'] ?? 0;
        mapped.add(item);
      }
      globalLeaveRequests = mapped;
    } catch (e) {
      debugPrint('Error in fetchAllLeaveRequests: $e');
    }
  }

  static Future<String?> uploadStorageFile({
    required String bucket,
    required String path,
    required Uint8List bytes,
  }) async {
    try {
      String contentType = 'application/octet-stream';
      final lower = path.toLowerCase();
      if (lower.endsWith('.pdf')) {
        contentType = 'application/pdf';
      } else if (lower.endsWith('.png')) {
        contentType = 'image/png';
      } else if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
        contentType = 'image/jpeg';
      }

      await supabase.storage.from(bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(upsert: true, contentType: contentType),
          );
      return supabase.storage.from(bucket).getPublicUrl(path);
    } catch (e) {
      debugPrint('Storage upload error ($bucket/$path): $e');
      return null;
    }
  }
}

// ====================================================
// ฟังก์ชันแจ้งเตือน SnackBar ทั่วไป
// ====================================================
void showAppSnackBar(
  BuildContext context, {
  required String message,
  bool isError = false,
  bool isWarning = false,
}) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        message,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
      ),
      backgroundColor: isError
          ? Colors.red.shade800
          : (isWarning ? Colors.orange.shade800 : const Color(0xFF1B5E20)),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      duration: const Duration(seconds: 3),
    ),
  );
}

