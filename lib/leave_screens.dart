import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// เชื่อมโยงตัวแปรส่วนกลางและระบบ PDF
import 'global_state.dart';
import 'pdf_service.dart';

// ====================================================
// Helper Functions & อนิเมชั่นเปลี่ยนหน้า
// ====================================================
Route createModernRoute(Widget page) {
  return PageRouteBuilder(
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curveAnimation = CurvedAnimation(parent: animation, curve: Curves.easeInOutCubic);
      return FadeTransition(
        opacity: curveAnimation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.04, 0),
            end: Offset.zero,
          ).animate(curveAnimation),
          child: child,
        ),
      );
    },
    transitionDuration: const Duration(milliseconds: 220),
  );
}

const List<String> thaiMonths = [
  '', 'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
  'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม'
];

String formatThaiDate(DateTime? d) {
  if (d == null) return '';
  return '${d.day} ${thaiMonths[d.month]} ${d.year + 543}';
}

String formatThaiDateTime(DateTime? d) {
  if (d == null) return '';
  final hour = d.hour.toString().padLeft(2, '0');
  final minute = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${thaiMonths[d.month]} ${d.year + 543} เวลา $hour:$minute น.';
}

String formatSubmissionDateTime(dynamic rawTimestamp, dynamic id) {
  DateTime? dt;
  if (rawTimestamp != null && rawTimestamp.toString().isNotEmpty) {
    dt = DateTime.tryParse(rawTimestamp.toString());
  }
  if (dt == null && id != null) {
    final ms = int.tryParse(id.toString());
    if (ms != null && ms > 1000000000000) {
      dt = DateTime.fromMillisecondsSinceEpoch(ms);
    }
  }
  if (dt == null) return '';
  final localDt = dt.toLocal();
  final day = localDt.day;
  final month = thaiMonths[localDt.month];
  final year = localDt.year + 543;
  final hour = localDt.hour.toString().padLeft(2, '0');
  final minute = localDt.minute.toString().padLeft(2, '0');
  return 'ยื่นเมื่อ: $day $month $year เวลา $hour:$minute น.';
}

int calculateDays(DateTime? start, DateTime? end) {
  if (start == null || end == null) return 0;
  if (end.isBefore(start)) return 0;
  return end.difference(start).inDays + 1;
}

DateTime? parseThaiDate(String? str) {
  if (str == null || str.trim().isEmpty) return null;
  try {
    final parts = str.trim().split(' ');
    if (parts.length >= 3) {
      final day = int.tryParse(parts[0]) ?? 1;
      final monthIdx = thaiMonths.indexOf(parts[1]);
      int year = int.tryParse(parts[2]) ?? 2569;
      if (year > 2400) year -= 543;
      return DateTime(year, monthIdx > 0 ? monthIdx : 1, day);
    }
  } catch (_) {}
  return null;
}

String formatCellNumber(int val) {
  return val > 0 ? '$val' : '-';
}

String formatPdfCell(dynamic val) {
  if (val == null) return '-';
  final num? n = num.tryParse(val.toString());
  if (n == null || n == 0) return '-';
  return n.toStringAsFixed(0);
}

String formatThaiBaht(double amount) {
  if (amount == 0) return 'ศูนย์บาทถ้วน';
  final List<String> numbers = ['', 'หนึ่ง', 'สอง', 'สาม', 'สี่', 'ห้า', 'หก', 'เจ็ด', 'แปด', 'เก้า'];
  final List<String> digits = ['', 'สิบ', 'ร้อย', 'พัน', 'หมื่น', 'แสน', 'ล้าน'];
  
  String convertInteger(int number) {
    if (number == 0) return '';
    String result = '';
    final s = number.toString();
    final len = s.length;
    for (int i = 0; i < len; i++) {
      final digit = int.parse(s[i]);
      final pos = len - i - 1;
      if (digit != 0) {
        if (pos == 1 && digit == 1) {
          result += 'สิบ';
        } else if (pos == 1 && digit == 2) {
          result += 'ยี่สิบ';
        } else if (pos == 0 && digit == 1 && len > 1 && s[i - 1] != '0') {
          result += 'เอ็ด';
        } else {
          result += numbers[digit] + digits[pos % 6];
        }
      }
      if (pos % 6 == 0 && pos > 0) {
        result += 'ล้าน';
      }
    }
    return result;
  }

  final int integerPart = amount.floor();
  final int satangPart = ((amount - integerPart) * 100).round();
  
  String text = '${convertInteger(integerPart)}บาท';
  if (satangPart == 0) {
    text += 'ถ้วน';
  } else {
    text += '${convertInteger(satangPart)}สตางค์';
  }
  return text;
}

Map<String, dynamic> _prepareTripData(Map<String, dynamic> req) {
  final copy = Map<String, dynamic>.from(req);
  copy['fullName'] = copy['fullName'] ?? copy['full_name'] ?? '';
  copy['position'] = getHighestPosition(copy['position'] ?? appUserData['position'] ?? 'อาจารย์', appUserData['positions']);
  copy['faculty'] = copy['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์';
  copy['department'] = (copy['department'] ?? '').toString().trim().isNotEmpty
      ? copy['department']
      : (appUserData['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์');
  copy['location'] = copy['location'] ?? '';
  copy['reason'] = copy['reason'] ?? '';
  copy['start'] = copy['start'] ?? copy['start_date'] ?? '';
  copy['end'] = copy['end'] ?? copy['end_date'] ?? '';
  copy['days'] = (copy['days'] ?? '1').toString();
  copy['transport'] = copy['transport'] ?? '';
  copy['licensePlate'] = copy['licensePlate'] ?? copy['license_plate'] ?? '';
  copy['budgetSourceType'] = copy['budgetSourceType'] ?? copy['budget_source_type'] ?? 'งบประมาณแผ่นดิน';
  copy['fiscalYear'] = copy['fiscalYear'] ?? copy['fiscal_year'] ?? '';
  copy['hasRelatedDept'] = copy['hasRelatedDept'] ?? copy['has_related_dept'] ?? false;
  copy['routeMapUrl'] = copy['routeMapUrl'] ?? copy['route_map_url'] ?? '';
  copy['attachmentUrl'] = copy['attachmentUrl'] ?? copy['attachment_url'] ?? '';

  final double dist = double.tryParse((copy['distanceKm'] ?? copy['distance_km'] ?? 0).toString()) ?? 0;
  copy['distanceKm'] = dist;

  final double totalExp = double.tryParse((copy['totalExpense'] ?? copy['total_expense'] ?? 0).toString()) ?? 0;
  copy['totalExpense'] = totalExp;

  double allowTotal = double.tryParse((copy['allowanceTotal'] ?? copy['allowance_total'] ?? 0).toString()) ?? 0;
  double allowRate = double.tryParse((copy['allowanceRate'] ?? copy['allowance_rate'] ?? 0).toString()) ?? 0;
  double roomTotal = double.tryParse((copy['accommodationTotal'] ?? copy['accommodation_total'] ?? 0).toString()) ?? 0;
  double roomRate = double.tryParse((copy['roomRate'] ?? copy['room_rate'] ?? 0).toString()) ?? 0;
  int rooms = int.tryParse((copy['roomCount'] ?? copy['room_count'] ?? 1).toString()) ?? 1;
  int nights = int.tryParse((copy['nightsCount'] ?? copy['nights_count'] ?? 1).toString()) ?? 1;
  double fuelTotal = double.tryParse((copy['fuelTotal'] ?? copy['fuel_total'] ?? 0).toString()) ?? 0;

  final rawExp = copy['expense_items'] ?? copy['expenseItems'];
  if (rawExp is List) {
    for (final it in rawExp) {
      if (it is Map) {
        if (it.containsKey('travelers') && it['travelers'] is List) {
          copy['travelers'] = it['travelers'];
        }
        if (it.containsKey('__meta__') && it['__meta__'] is Map) {
          final m = it['__meta__'] as Map;
          allowTotal = double.tryParse((m['allowanceTotal'] ?? allowTotal).toString()) ?? allowTotal;
          allowRate = double.tryParse((m['allowanceRate'] ?? allowRate).toString()) ?? allowRate;
          roomTotal = double.tryParse((m['accommodationTotal'] ?? roomTotal).toString()) ?? roomTotal;
          roomRate = double.tryParse((m['roomRate'] ?? roomRate).toString()) ?? roomRate;
          rooms = int.tryParse((m['roomCount'] ?? rooms).toString()) ?? rooms;
          nights = int.tryParse((m['nightsCount'] ?? nights).toString()) ?? nights;
          fuelTotal = double.tryParse((m['fuelTotal'] ?? fuelTotal).toString()) ?? fuelTotal;
          copy['projectFundingName'] = m['projectFundingName'] ?? copy['projectFundingName'] ?? '';
          if ((m['department'] ?? '').toString().trim().isNotEmpty) {
            copy['department'] = m['department'];
          }
        }
      }
    }
  }

  final int dInt = int.tryParse(copy['days'].toString()) ?? 1;
  if (fuelTotal == 0 && dist > 0) {
    fuelTotal = dist * 4 * 2;
  }
  if (allowTotal > 0 && allowRate == 0 && dInt > 0) {
    allowRate = allowTotal / dInt;
  }
  if (roomTotal > 0 && roomRate == 0 && nights > 0) {
    roomRate = roomTotal / (rooms * nights);
  }

  copy['allowanceTotal'] = allowTotal;
  copy['allowanceRate'] = allowRate;
  copy['accommodationTotal'] = roomTotal;
  copy['roomRate'] = roomRate;
  copy['roomCount'] = rooms;
  copy['nightsCount'] = nights;
  copy['fuelTotal'] = fuelTotal;

  return copy;
}

Future<void> exportRequestToWord(BuildContext context, Map<String, dynamic> req) async {
  try {
    final bool isTrip = req['isTrip'] == true || req['is_trip'] == true;
    final String category = (req['category'] ?? '').toString();
    final bool isWithExp = !category.contains('ไม่เบิก') &&
        (category.contains('เบิกค่าใช้จ่าย') ||
         req['isExpenseClaim'] == true ||
         req['is_expense_claim'] == true);

    final today = DateTime.now();
    final todayThai = '${today.day} ${thaiMonths[today.month]} ${today.year + 543}';
    String htmlContent = '';
    String fileName = '';

    if (isTrip) {
      final trip = _prepareTripData(req);
      final teacherName = (trip['fullName'] ?? '').toString();
      final position = getHighestPosition(trip['position'] ?? 'อาจารย์');
      final faculty = (trip['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์').toString();
      final department = (trip['department'] ?? appUserData['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์').toString();
      final affiliationText = formatDepartmentAffiliation(position, department, faculty);
      final reason = (trip['reason'] ?? '-').toString();
      final start = (trip['start'] ?? '-').toString();
      final end = (trip['end'] ?? '-').toString();
      final location = (trip['location'] ?? '-').toString();
      final transport = (trip['transport'] ?? 'รถยนต์ส่วนบุคคล').toString();
      final license = (trip['licensePlate'] ?? '').toString();
      final budgetType = (trip['budgetSourceType'] ?? 'งบประมาณแผ่นดิน').toString();
      final fiscalYear = (trip['fiscalYear'] ?? '${today.year + 543}').toString();
      final int daysCount = int.tryParse((trip['days'] ?? '1').toString()) ?? 1;
      final double distKm = double.tryParse((trip['distanceKm'] ?? 0).toString()) ?? 0;
      final double allowRate = double.tryParse((trip['allowanceRate'] ?? 0).toString()) ?? 0;
      final double roomRate = double.tryParse((trip['roomRate'] ?? 0).toString()) ?? 0;
      final int rooms = int.tryParse((trip['roomCount'] ?? 1).toString()) ?? 1;
      final int nights = int.tryParse((trip['nightsCount'] ?? 1).toString()) ?? 1;

      List<Map<String, dynamic>> travelers = [];
      if (trip['travelers'] is List && (trip['travelers'] as List).isNotEmpty) {
        travelers = List<Map<String, dynamic>>.from(trip['travelers']);
      } else {
        travelers = [
          {
            'name': teacherName,
            'days': daysCount,
            'allowance': trip['allowanceTotal'] ?? 0.0,
            'accommodation': trip['accommodationTotal'] ?? 0.0,
            'transport': trip['fuelTotal'] ?? 0.0,
            'other': 0.0,
            'total': trip['totalExpense'] ?? 0.0,
          }
        ];
      }

      double sumAllow = 0, sumAccom = 0, sumTrans = 0, sumOther = 0, grandTotal = 0;
      for (final t in travelers) {
        sumAllow += double.tryParse((t['allowance'] ?? 0).toString()) ?? 0;
        sumAccom += double.tryParse((t['accommodation'] ?? 0).toString()) ?? 0;
        sumTrans += double.tryParse((t['transport'] ?? 0).toString()) ?? 0;
        sumOther += double.tryParse((t['other'] ?? 0).toString()) ?? 0;
        grandTotal += double.tryParse((t['total'] ?? 0).toString()) ?? 0;
      }
      if (grandTotal == 0) grandTotal = sumAllow + sumAccom + sumTrans + sumOther;
      final totalText = formatThaiBaht(grandTotal);

      final rawRef = (trip['refDocumentTitle'] ?? req['ref_document_title'] ?? '').toString();
      final List<String> refDocs = rawRef.split(' | ').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

      String travelerRowsHtml = '';
      for (int i = 0; i < travelers.length; i++) {
        final t = travelers[i];
        travelerRowsHtml += '''
        <tr>
          <td style="text-align:center;">${i + 1}</td>
          <td>${t['name'] ?? ''}</td>
          <td style="text-align:center;">${t['days'] ?? daysCount}</td>
          <td style="text-align:center;">${formatPdfCell(t['allowance'])}</td>
          <td style="text-align:center;">${formatPdfCell(t['accommodation'])}</td>
          <td style="text-align:center;">${formatPdfCell(t['transport'])}</td>
          <td style="text-align:center;">${formatPdfCell(t['other'])}</td>
          <td style="text-align:center; font-weight:bold;">${formatPdfCell(t['total'])}</td>
        </tr>
        ''';
      }

      fileName = 'CPRU-001_${teacherName.replaceAll(' ', '_')}.doc';
      htmlContent = '''
<html xmlns:o='urn:schemas-microsoft-com:office:office' xmlns:w='urn:schemas-microsoft-com:office:word' xmlns='http://www.w3.org/TR/REC-html40'>
<head><meta charset='utf-8'><title>CPRU-001</title>
<style>
  body { font-family: 'TH SarabunPSK', 'Sarabun', sans-serif; font-size: 16pt; line-height: 1.35; }
  table { border-collapse: collapse; width: 100%; font-family: 'TH SarabunPSK', 'Sarabun', sans-serif; font-size: 15pt; }
  th, td { border: 1px solid black; padding: 4px 6px; }
  .box { border: 1px solid black; padding: 8px 12px; margin-bottom: 10px; }
</style>
</head>
<body>
  <h2 style="text-align:center; font-size: 24pt; margin-bottom: 6px;">บันทึกข้อความ</h2>
  <p style="margin:2px 0;"><b>ส่วนราชการ:</b> $faculty สำนักงานคณบดี โทร 0 4481 5111 ต่อ 4100</p>
  <p style="margin:2px 0;"><b>ที่:</b> อว .................................................. &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; <b>วันที่:</b> $todayThai</p>
  <p style="margin:2px 0;"><b>เรื่อง:</b> ${isWithExp ? 'ขออนุมัติไปราชการโดยเบิกค่าใช้จ่าย' : 'ขออนุญาตไปราชการโดยไม่เบิกค่าใช้จ่ายในการเดินทางไปราชการ'}</p>
  <hr style="border: 1px solid black;" />
  <p><b>เรียน</b> อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ</p>
  <p><b>สรุปเรื่อง</b><br/>
  &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;ด้วย$faculty มีความประสงค์จะขออนุญาตให้ <b>${travelers.length > 1 ? '$teacherName และคณะ รวม ${travelers.length} คน' : teacherName}</b> $affiliationText เดินทางไปราชการ เพื่อ$reason ระหว่างวันที่ $start ถึง $end ณ $location ${isWithExp ? 'โดยมีสิทธิเบิกค่าใช้จ่ายจาก$budgetType $faculty ประจำปีงบประมาณ พ.ศ. $fiscalYear ตามประกาศมหาวิทยาลัยราชภัฏชัยภูมิ เรื่อง หลักเกณฑ์การเบิกค่าใช้จ่ายในการเดินทางไปราชการ พ.ศ. 2566' : 'โดยไม่เบิกค่าใช้จ่ายในการเดินทางไปราชการ'}</p>
  ${isWithExp ? '''
  <div style="margin-left: 30px;">
    <p style="margin:2px 0;">ซึ่งจำนวนเงินที่ใช้ในการขอเบิกค่าใช้จ่ายในการเดินทางไปราชการ ดังนี้</p>
    <p style="margin:2px 0;">1. ค่าเบี้ยเลี้ยงอาจารย์ (${travelers.length} คน x ${allowRate.toStringAsFixed(0)} บาท x $daysCount วัน) เป็นเงิน ${sumAllow.toStringAsFixed(0)} บาท</p>
    <p style="margin:2px 0;">2. ค่าที่พัก (${roomRate.toStringAsFixed(0)} บาท x $rooms ห้อง x $nights คืน) เป็นเงิน ${sumAccom.toStringAsFixed(0)} บาท</p>
    <p style="margin:2px 0;">3. ค่าน้ำมันเชื้อเพลิง (${distKm.toStringAsFixed(0)} กิโลเมตร x 4 บาท x 2 ไป-กลับ) เป็นเงิน ${sumTrans.toStringAsFixed(0)} บาท</p>
    ${sumOther > 0 ? '<p style="margin:2px 0;">4. ค่าใช้จ่ายอื่น ๆ เป็นเงิน ${sumOther.toStringAsFixed(0)} บาท</p>' : ''}
    <p style="margin:2px 0;"><b>รวมทั้งสิ้น (-$totalText-) เป็นเงิน ${grandTotal.toStringAsFixed(0)} บาท</b></p>
  </div>
  ''' : ''}
  <p><b>ข้อกฎหมาย/ข้อมูลประกอบการพิจารณา/เอกสารที่เกี่ยวข้อง</b><br/>
  ${refDocs.isNotEmpty ? refDocs.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('<br/>') : '1. โครงการ/หนังสือสั่งการ/เอกสารที่เกี่ยวข้องในการไปราชการ'}
  ${isWithExp ? '<br/>${refDocs.length + 1}. ประมาณการค่าใช้จ่าย และเอกสารที่เกี่ยวข้อง' : ''}
  </p>
  <p><b>จึงเรียนมาเพื่อโปรดพิจารณา</b><br/>
  1. อนุญาตให้บุคลากรเดินทางไปราชการ ระหว่างวันที่ $start ถึง $end<br/>
  2. อนุญาตให้เดินทางด้วย $transport ${license.isNotEmpty ? 'หมายเลขทะเบียน $license' : ''}<br/>
  ${isWithExp ? '3. อนุมัติให้เบิกจาก$budgetType ประจำปีงบประมาณ $fiscalYear จำนวน ${grandTotal.toStringAsFixed(0)} บาท' : ''}
  </p>
  <p style="text-align:right; margin-top:20px;">
    (ลงชื่อ).................................................................<br/>
    (นางมาลินี วาสสามัคคี)<br/>
    เจ้าหน้าที่บริหารงานทั่วไป
  </p>
  <div class="box">
    <b>ความเห็นผู้บังคับบัญชาตามสายงาน</b><br/>
    เรียน อธิการบดี<br/>
    ................................................................................................................<br/>
    <p style="text-align:right; margin:4px 0;">
      (ลงชื่อ).......................................................<br/>
      (ผู้ช่วยศาสตราจารย์ ดร.สิริศักดิ์ อาจวิชัย)<br/>
      คณบดีคณะศิลปศาสตร์และวิทยาศาสตร์<br/>
      วดป............................................................
    </p>
  </div>
  <div class="box">
    <b>การพิจารณา/สั่งการ</b><br/>
    อนุญาตให้บุคลากรไปราชการ ระหว่างวันที่ $start ถึง $end<br/>
    อนุญาตให้เดินทางด้วย $transport ${license.isNotEmpty ? 'หมายเลขทะเบียน $license' : ''}<br/>
    ${isWithExp ? 'อนุมัติให้เบิกจาก$budgetType ประจำปีงบประมาณ $fiscalYear จำนวน ${grandTotal.toStringAsFixed(0)} บาท<br/>' : ''}
    ให้สรุปรายงานการเดินทางไปราชการภายหลังจากเดินทางกลับทันที<br/>
    <p style="text-align:right; margin:4px 0;">
      (ลงชื่อ).......................................................<br/>
      (ผู้ช่วยศาสตราจารย์ ดร.ฉัตรณรงค์ศักดิ์ สุธรรมดี)<br/>
      รองอธิการบดีฝ่ายวิชาการ ปฏิบัติราชการแทน<br/>
      อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ<br/>
      วดป............................................................
    </p>
  </div>
  ${isWithExp ? '''
  <br clear="all" style="page-break-before:always" />
  <h3 style="text-align:center;">ประมาณการค่าใช้จ่ายในการเดินทางไปราชการหน่วยงาน $faculty<br/>วันที่ไปราชการ ระหว่างวันที่ $start ถึง $end</h3>
  <table>
    <thead>
      <tr style="background-color:#eeeeee;">
        <th>ที่</th>
        <th>ชื่อ-สกุล</th>
        <th>จำนวน (วัน)</th>
        <th>เบี้ยเลี้ยง</th>
        <th>ที่พัก</th>
        <th>พาหนะ</th>
        <th>อื่น ๆ</th>
        <th>รวม</th>
      </tr>
    </thead>
    <tbody>
      $travelerRowsHtml
      <tr style="font-weight:bold; background-color:#f9f9f9;">
        <td></td>
        <td style="text-align:center;">รวมเงินทั้งสิ้น</td>
        <td style="text-align:center;">$daysCount</td>
        <td style="text-align:center;">${sumAllow > 0 ? sumAllow.toStringAsFixed(0) : '-'}</td>
        <td style="text-align:center;">${sumAccom > 0 ? sumAccom.toStringAsFixed(0) : '-'}</td>
        <td style="text-align:center;">${sumTrans > 0 ? sumTrans.toStringAsFixed(0) : '-'}</td>
        <td style="text-align:center;">${sumOther > 0 ? sumOther.toStringAsFixed(0) : '-'}</td>
        <td style="text-align:center;">${grandTotal.toStringAsFixed(0)}</td>
      </tr>
    </tbody>
  </table>
  ''' : ''}
</body>
</html>
''';
    } else {
      final fullName = (req['fullName'] ?? req['full_name'] ?? '').toString();
      final position = getHighestPosition(req['position'] ?? 'อาจารย์');
      final faculty = (req['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์').toString();
      final reason = (req['reason'] ?? '-').toString();
      final start = (req['start'] ?? req['start_date'] ?? '-').toString();
      final end = (req['end'] ?? req['end_date'] ?? '-').toString();
      final days = (req['days'] ?? '1').toString();
      final contact = (req['contact'] ?? '-').toString();
      final delegate = (req['delegate'] ?? '-').toString();

      fileName = 'ใบลา_${category}_${fullName.replaceAll(' ', '_')}.doc';
      htmlContent = '''
<html xmlns:o='urn:schemas-microsoft-com:office:office' xmlns:w='urn:schemas-microsoft-com:office:word' xmlns='http://www.w3.org/TR/REC-html40'>
<head><meta charset='utf-8'><title>แบบใบ$category</title>
<style>
  body { font-family: 'TH SarabunPSK', 'Sarabun', sans-serif; font-size: 16pt; line-height: 1.4; }
</style>
</head>
<body>
  <h2 style="text-align:center; font-size: 22pt;">แบบใบ$category</h2>
  <p style="text-align:right;">เขียนที่ มหาวิทยาลัยราชภัฏชัยภูมิ<br/>วันที่ $todayThai</p>
  <p><b>เรื่อง</b> ขออนุญาต$category<br/><b>เรียน</b> อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ</p>
  <p>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;ข้าพเจ้า <b>$fullName</b> ตำแหน่ง <b>$position</b> สังกัด <b>$faculty</b><br/>
  ขอ$category เนื่องจาก $reason<br/>
  ตั้งแต่วันที่ <b>$start</b> ถึงวันที่ <b>$end</b> มีกำหนด <b>$days</b> วัน<br/>
  ในระหว่างลาจะติดต่อข้าพเจ้าได้ที่ $contact<br/>
  ซึ่งในระหว่างลานี้ ข้าพเจ้าได้มอบหมายให้ <b>$delegate</b> เป็นผู้ดูแลปฏิบัติและรับผิดชอบงานแทนข้าพเจ้า</p>
  <p>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;จึงเรียนมาเพื่อโปรดพิจารณาอนุญาต</p>
  <br/>
  <table style="width:100%; border:none;">
    <tr>
      <td style="text-align:center; border:none;">
        (ลงชื่อ).....................................................<br/>
        ($fullName)<br/>
        ผู้ขออนุญาต/มอบหมายงาน
      </td>
      <td style="text-align:center; border:none;">
        (ลงชื่อ).....................................................<br/>
        ($delegate)<br/>
        ผู้ดูแลรับผิดชอบ/รับมอบหมายงาน
      </td>
    </tr>
  </table>
</body>
</html>
''';
    }

    final bytes = utf8.encode('﻿$htmlContent');
    final base64Data = base64Encode(bytes);
    final dataUri = Uri.parse('data:application/msword;charset=utf-8;base64,$base64Data');
    await launchUrl(dataUri, mode: LaunchMode.externalApplication);
    if (context.mounted) {
      showAppSnackBar(context, message: 'ส่งออกไฟล์ Word ($fileName) เรียบร้อยแล้ว');
    }
  } catch (e) {
    if (context.mounted) {
      showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการส่งออกไฟล์ Word: $e', isError: true);
    }
  }
}

Widget buildLeaveSectionCard({
  required String title,
  required IconData icon,
  required Color color,
  required Widget child,
}) {
  return SizedBox(
    width: double.infinity,
    child: Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            child,
          ],
        ),
      ),
    ),
  );
}

PreferredSizeWidget buildCustomFormAppBar({
  required BuildContext context,
  required String title,
  required String subtitle,
  required IconData icon,
  required List<Color> gradientColors,
  String badgeText = 'CPRU E-FORM',
  PreferredSizeWidget? bottom,
}) {
  return PreferredSize(
    preferredSize: Size.fromHeight(bottom != null ? 116 : 68),
    child: Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: gradientColors.first.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Material(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.maybePop(context),
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.2,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 5, height: 5, decoration: const BoxDecoration(color: Colors.amberAccent, shape: BoxShape.circle)),
                        const SizedBox(width: 5),
                        Text(badgeText, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.3)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (bottom != null) bottom,
          ],
        ),
      ),
    ),
  );
}

Future<void> showTeacherSearchDialog({
  required BuildContext context,
  required String title,
  required Function(Map<String, dynamic>) onSelected,
  bool filterOutMe = true,
}) async {
  List<Map<String, dynamic>> teacherList = [];
  bool isLoading = true;

  try {
    final res = await supabase.from('profiles').select().ilike('role', '%อาจารย์%');
    teacherList = List<Map<String, dynamic>>.from(res)
        .where((t) => t['is_active'] != false)
        .toList();
  } catch (e) {
    debugPrint('Error fetching teachers: $e');
  } finally {
    isLoading = false;
  }

  if (!context.mounted) return;

  showDialog(
    context: context,
    builder: (ctx) {
      String query = '';
      return StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final myEmpId = (appUserData['employeeId'] ?? appUserData['id'] ?? '').toString().toLowerCase();
          final myFirstName = (appUserData['firstName'] ?? '').toString().trim().toLowerCase();

          final filtered = teacherList.where((t) {
            final id = (t['id'] ?? '').toString().toLowerCase();
            final name = '${t['title'] ?? ''} ${t['first_name'] ?? ''} ${t['last_name'] ?? ''}'.toLowerCase();

            if (filterOutMe) {
              if (id == myEmpId || (myFirstName.isNotEmpty && name.contains(myFirstName))) {
                return false;
              }
            }

            final q = query.trim().toLowerCase();
            if (q.isEmpty) return true;
            return id.contains(q) || name.contains(q);
          }).toList();

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.person_search_outlined, color: Color(0xFF1B5E20)),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
              ],
            ),
            content: SizedBox(
              width: 500,
              height: 400,
              child: Column(
                children: [
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'พิมพ์รหัสพนักงาน หรือชื่อ-นามสกุล...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onChanged: (val) => setDialogState(() => query = val),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : filtered.isEmpty
                            ? const Center(child: Text('ไม่พบบุคลากรที่ตรงกับคำค้นหา', style: TextStyle(color: Colors.grey)))
                            : ListView.separated(
                                itemCount: filtered.length,
                                separatorBuilder: (context, index) => const Divider(height: 1),
                                itemBuilder: (context, index) {
                                  final item = filtered[index];
                                  final fullName = '${item['title'] ?? ''} ${item['first_name'] ?? ''} ${item['last_name'] ?? ''}'.trim();
                                  final empId = item['id'] ?? '';
                                  final faculty = item['faculty'] ?? '';

                                  return ListTile(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    leading: const CircleAvatar(
                                      backgroundColor: Color(0xFFE8F5E9),
                                      child: Icon(Icons.person, color: Color(0xFF1B5E20), size: 20),
                                    ),
                                    title: Text(fullName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                                    subtitle: Text('รหัส: $empId | $faculty', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
                                    trailing: const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
                                    onTap: () {
                                      onSelected(item);
                                      Navigator.pop(ctx);
                                    },
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
            ],
          );
        },
      );
    },
  );
}


void showRequestTrackingDialog(BuildContext context, Map<String, dynamic> item) {
  final int currentStage = int.tryParse((item['currentStage'] ?? item['current_stage'] ?? 0).toString()) ?? 0;
  final bool isTrip = item['isTrip'] == true || item['is_trip'] == true;
  final String status = (item['status'] ?? '').toString();
  final bool isApproved = status == 'อนุมัติเรียบร้อย' || status.contains('อนุมัติเรียบร้อย');
  final bool isCancelled = status == 'ยกเลิกแล้ว' || status == 'ไม่อนุมัติ';
  final rawSigners = (item['signers'] as Map<dynamic, dynamic>?) ?? {};

  final submitTimeText = formatSubmissionDateTime(item['created_at'], item['id']);
  final fullName = (item['fullName'] ?? item['full_name'] ?? '').toString();

  final bool hasSigner0 = rawSigners.containsKey('0') || rawSigners.containsKey(0);
  final bool hasSigner1 = rawSigners.containsKey('1') || rawSigners.containsKey(1);
  final bool hasSigner2 = rawSigners.containsKey('2') || rawSigners.containsKey(2);
  final bool hasSigner3 = rawSigners.containsKey('3') || rawSigners.containsKey(3);

  final steps = isTrip
      ? [
          {
            'title': '1. อาจารย์ยื่นคำขอไปราชการ (CPRU-001)',
            'desc': 'ผู้เดินทางกรอกข้อมูลครบถ้วนและส่งคำขอตรงถึงเจ้าหน้าที่',
            'signer': 'ยื่นโดย: $fullName${submitTimeText.isNotEmpty ? ' • $submitTimeText' : ''}',
            'isDone': true,
            'isActive': false,
          },
          {
            'title': '2. เจ้าหน้าที่บริหารงานทั่วไป ตรวจสอบ/พิมพ์เอกสาร',
            'desc': 'ตรวจสอบงบประมาณ พิมพ์เอกสารจริง และนำเสนอผู้บริหารตามลำดับ',
            'signer': hasSigner0
                ? (isCancelled && (rawSigners['0'] ?? rawSigners[0])['action'] == 'ยกเลิกคำขอ'
                    ? 'ยกเลิกคำขอโดย: ${(rawSigners['0'] ?? rawSigners[0])['name']}'
                    : 'ตรวจสอบและเสนอเรื่องโดย: ${(rawSigners['0'] ?? rawSigners[0])['name']} (${(rawSigners['0'] ?? rawSigners[0])['date'] ?? ''})')
                : (isCancelled ? 'คำขอถูกยกเลิกแล้ว' : 'รอเจ้าหน้าที่ตรวจสอบและพิมพ์เอกสาร'),
            'isDone': (!isCancelled && currentStage > 0) || isApproved || (hasSigner0 && !isCancelled),
            'isActive': !isCancelled && currentStage == 0 && !isApproved,
          },
          {
            'title': '3. คณบดีคณะศิลปศาสตร์และวิทยาศาสตร์ ลงนามเห็นชอบ',
            'desc': 'ผู้บังคับบัญชาตามสายงานลงนามในเอกสารจริง',
            'signer': hasSigner1
                ? 'เห็นชอบแล้วโดย: ${(rawSigners['1'] ?? rawSigners[1])['name']} (${(rawSigners['1'] ?? rawSigners[1])['date'] ?? ''})'
                : (isCancelled ? 'ยกเลิกคำขอ' : 'รอนำเสนอคณบดีให้ความเห็นชอบ'),
            'isDone': (!isCancelled && currentStage > 1) || isApproved || hasSigner1,
            'isActive': !isCancelled && currentStage == 1 && !isApproved,
          },
          {
            'title': '4. อธิการบดี / รองอธิการบดี ลงนามอนุมัติคำสั่ง',
            'desc': 'ผู้มีอำนาจสั่งการลงนามอนุมัติคำสั่งเดินทางไปราชการ',
            'signer': isApproved || (!isCancelled && currentStage == 4)
                ? 'อนุมัติเรียบร้อยแล้วโดย: ${(rawSigners['2'] ?? rawSigners[2] ?? {})['name'] ?? 'ผู้ช่วยศาสตราจารย์ ดร.ฉัตรณรงค์ศักดิ์ สุธรรมดี'}'
                : (isCancelled ? 'คำขอนี้ถูกยกเลิกแล้ว' : 'รอนำเสนอผู้มีอำนาจสั่งการลงนามอนุมัติ'),
            'isDone': isApproved || (!isCancelled && currentStage == 4),
            'isActive': !isCancelled && currentStage == 2 && !isApproved,
          },
        ]
      : [
          {
            'title': '1. ยื่นคำขอลา',
            'desc': 'ผู้ขอส่งใบลาเข้าสู่ระบบ',
            'signer': 'ยื่นโดย: $fullName${submitTimeText.isNotEmpty ? ' ($submitTimeText)' : ''}',
            'isDone': true,
            'isActive': false,
          },
          {
            'title': '2. เจ้าหน้าที่ธุรการ/งานบุคคล (ลำดับที่ 0)',
            'desc': 'ตรวจสอบเอกสารและโควตาวันลา แล้วส่งต่อประธานสาขาวิชา / ผู้ช่วยคณบดี',
            'signer': hasSigner0 ? 'ดำเนินการโดย: ${(rawSigners['0'] ?? rawSigners[0])['name']}' : (isCancelled ? 'ยกเลิกคำขอ' : 'รอเจ้าหน้าที่ตรวจสอบ'),
            'isDone': (!isCancelled && currentStage > 0) || isApproved || (hasSigner0 && !isCancelled),
            'isActive': !isCancelled && currentStage == 0 && !isApproved,
          },
          {
            'title': '3. ประธานสาขาวิชา / ผู้ช่วยคณบดี (ลำดับที่ 1)',
            'desc': 'พิจารณากลั่นกรองขั้นต้น แล้วส่งต่อรองคณบดี',
            'signer': hasSigner1 ? 'ลงนามแล้วโดย: ${(rawSigners['1'] ?? rawSigners[1])['name']}' : (currentStage == 1 && !isCancelled ? 'รอประธานสาขาวิชา / ผู้ช่วยคณบดี พิจารณา' : null),
            'isDone': (!isCancelled && currentStage > 1) || isApproved || hasSigner1,
            'isActive': !isCancelled && currentStage == 1 && !isApproved,
          },
          {
            'title': '4. รองคณบดี (ลำดับที่ 2)',
            'desc': 'พิจารณากลั่นกรองตามสายงาน แล้วส่งต่อคณบดี',
            'signer': hasSigner2 ? 'ลงนามแล้วโดย: ${(rawSigners['2'] ?? rawSigners[2])['name']}' : (currentStage == 2 && !isCancelled ? 'รอรองคณบดี พิจารณากลั่นกรอง' : null),
            'isDone': (!isCancelled && currentStage > 2) || isApproved || hasSigner2,
            'isActive': !isCancelled && currentStage == 2 && !isApproved,
          },
          {
            'title': '5. คณบดีอนุมัติ (ลำดับที่ 3 - ขั้นสุดท้าย)',
            'desc': 'พิจารณาอนุมัติใบลาขั้นสุดท้าย',
            'signer': hasSigner3 ? 'อนุมัติแล้วโดย: ${(rawSigners['3'] ?? rawSigners[3])['name']}' : (isCancelled ? 'คำขอนี้ถูกยกเลิกแล้ว' : (currentStage == 3 ? 'รอคณบดี พิจารณาอนุมัติ' : null)),
            'isDone': isApproved || (!isCancelled && currentStage == 4),
            'isActive': !isCancelled && currentStage == 3 && !isApproved,
          },
        ];

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          const Icon(Icons.alt_route_rounded, color: Color(0xFF1B5E20)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'ลำดับขั้นตอนคำขอ: ${item['category'] ?? ''}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ผู้ยื่นคำขอ: $fullName', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
              const SizedBox(height: 2),
              Text('ช่วงเวลา: ${item['start'] ?? item['start_date']} ถึง ${item['end'] ?? item['end_date']} (${item['days']} วัน)', style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
              const SizedBox(height: 14),
              for (int i = 0; i < steps.length; i++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: (steps[i]['isDone'] as bool)
                              ? const Color(0xFF1B5E20)
                              : ((steps[i]['isActive'] as bool) ? Colors.amber.shade700 : Colors.grey.shade300),
                          child: Icon(
                            (steps[i]['isDone'] as bool)
                                ? Icons.check
                                : ((steps[i]['isActive'] as bool) ? Icons.hourglass_top_rounded : Icons.circle),
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                        if (i < steps.length - 1)
                          Container(
                            width: 2,
                            height: 38,
                            color: (steps[i]['isDone'] as bool) ? const Color(0xFF1B5E20) : Colors.grey.shade300,
                          ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            steps[i]['title'] as String,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: (steps[i]['isDone'] as bool)
                                  ? const Color(0xFF0F172A)
                                  : ((steps[i]['isActive'] as bool) ? Colors.amber.shade900 : Colors.grey),
                            ),
                          ),
                          Text(steps[i]['desc'] as String, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                          if (steps[i]['signer'] != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(steps[i]['signer'] as String, style: const TextStyle(fontSize: 11.5, color: Color(0xFF1B5E20), fontWeight: FontWeight.bold)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด')),
      ],
    ),
  );
}

class _AnimatedMenuCard extends StatefulWidget {
  final String title;
  final String desc;
  final IconData icon;
  final Color color;
  final String? badge;
  final VoidCallback onTap;

  const _AnimatedMenuCard({
    required this.title,
    required this.desc,
    required this.icon,
    required this.color,
    this.badge,
    required this.onTap,
  });

  @override
  State<_AnimatedMenuCard> createState() => _AnimatedMenuCardState();
}

class _AnimatedMenuCardState extends State<_AnimatedMenuCard> {
  bool isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => isHovered = true),
      onExit: (_) => setState(() => isHovered = false),
      child: AnimatedScale(
        scale: isHovered ? 1.02 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isHovered ? widget.color.withValues(alpha: 0.6) : Colors.grey.shade200,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: isHovered ? widget.color.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.02),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: widget.color.withValues(alpha: 0.12),
                      child: Icon(widget.icon, color: widget.color, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  widget.title,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.bold,
                                    color: isHovered ? widget.color : const Color(0xFF0F172A),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (widget.badge != null) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: widget.color.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    widget.badge!,
                                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: widget.color),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(widget.desc, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 14,
                      color: isHovered ? widget.color : Colors.grey.shade400,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleActionCard extends StatefulWidget {
  final String title;
  final String desc;
  final IconData icon;
  final Color accentColor;
  final String roleBadge;
  final String? statusBadge;
  final IconData watermarkIcon;
  final VoidCallback onTap;

  const _RoleActionCard({
    required this.title,
    required this.desc,
    required this.icon,
    required this.accentColor,
    required this.roleBadge,
    this.statusBadge,
    required this.watermarkIcon,
    required this.onTap,
  });

  @override
  State<_RoleActionCard> createState() => _RoleActionCardState();
}

class _RoleActionCardState extends State<_RoleActionCard> {
  bool isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => isHovered = true),
      onExit: (_) => setState(() => isHovered = false),
      child: AnimatedScale(
        scale: isHovered ? 1.02 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isHovered ? widget.accentColor.withValues(alpha: 0.6) : Colors.grey.shade200,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: isHovered ? widget.accentColor.withValues(alpha: 0.14) : Colors.black.withValues(alpha: 0.02),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                Positioned(
                  right: -10,
                  top: -10,
                  bottom: -10,
                  child: IgnorePointer(
                    child: Container(
                      width: 130,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Colors.white.withValues(alpha: 0.0),
                            widget.accentColor.withValues(alpha: 0.06),
                          ],
                        ),
                      ),
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Icon(
                          widget.watermarkIcon,
                          size: 78,
                          color: widget.accentColor.withValues(alpha: 0.09),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 4.5,
                    color: widget.accentColor,
                  ),
                ),
                Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: widget.onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: widget.accentColor.withValues(alpha: 0.12),
                            child: Icon(widget.icon, color: widget.accentColor, size: 24),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        widget.title,
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.bold,
                                          color: isHovered ? widget.accentColor : const Color(0xFF0F172A),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.shade100,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: Colors.amber.shade300, width: 0.8),
                                      ),
                                      child: Text(
                                        widget.roleBadge,
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  widget.desc,
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (widget.statusBadge != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: widget.statusBadge!.contains('รอ') ? Colors.amber.shade100 : Colors.green.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: widget.statusBadge!.contains('รอ') ? Colors.amber.shade300 : Colors.green.shade300),
                              ),
                              child: Text(
                                widget.statusBadge!,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: widget.statusBadge!.contains('รอ') ? Colors.amber.shade900 : Colors.green.shade900,
                                ),
                              ),
                            ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: isHovered ? widget.accentColor : Colors.grey.shade400,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LeaveManagementTab extends StatefulWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic> stats;

  const LeaveManagementTab({super.key, required this.profile, required this.stats});

  @override
  State<LeaveManagementTab> createState() => _LeaveManagementTabState();
}

class _LeaveManagementTabState extends State<LeaveManagementTab> {
  int _getRoleStage(String role, {bool isTrip = false}) {
    if (role == 'admin') return 99;
    if (isTrip) {
      if (role == 'เจ้าหน้าที่') return 0;
      return -1;
    } else {
      if (role == 'เจ้าหน้าที่') return 0;
      if (role == 'ประธานสาขาวิชา' || role == 'ประธานสาขา' || role == 'ผู้ช่วยคณบดี') return 1;
      if (role == 'รองคณบดี') return 2;
      if (role == 'คณบดี') return 3;
      return -1;
    }
  }

  String _getStageName(int stage, {bool isTrip = false}) {
    if (isTrip) {
      switch (stage) {
        case 0: return 'รอเจ้าหน้าที่ตรวจสอบ/พิมพ์เอกสาร';
        case 1: return 'ส่งต่อลำดับที่ 1: รอคณบดีให้ความเห็นชอบ';
        case 2: return 'ส่งต่อลำดับที่ 2: คณบดีเห็นชอบแล้ว (รออธิการบดีอนุมัติ)';
        case 4: return 'อนุมัติเรียบร้อย (เสร็จสมบูรณ์)';
        case 5: return 'ไม่อนุมัติ / ยกเลิก';
        default: return '-';
      }
    } else {
      switch (stage) {
        case 0: return 'รอเจ้าหน้าที่ตรวจสอบเอกสาร';
        case 1: return 'ส่งต่อลำดับที่ 1: รอประธานสาขาวิชา / ผู้ช่วยคณบดี พิจารณา';
        case 2: return 'ส่งต่อลำดับที่ 2: รอรองคณบดี พิจารณากลั่นกรอง';
        case 3: return 'ส่งต่อลำดับที่ 3: รอคณบดี พิจารณาอนุมัติ';
        case 4: return 'อนุมัติเรียบร้อย (ครบทุกขั้นตอน)';
        case 5: return 'ไม่อนุมัติ / ยกเลิก';
        default: return '-';
      }
    }
  }

  Future<void> _submitRequestToDb(Map<String, dynamic> req) async {
    try {
      final now = DateTime.now();
      final nowStr = now.toIso8601String();
      final signDateTime = formatThaiDateTime(now);

      final Map<String, dynamic> sanitizedSigners = {};
      final rawSigners = req['signers'];
      if (rawSigners is Map) {
        rawSigners.forEach((k, v) {
          sanitizedSigners[k.toString()] = v;
        });
      }

      if (sanitizedSigners.containsKey('0') && sanitizedSigners['0'] is Map) {
        sanitizedSigners['0']['date'] = signDateTime;
      }

      final attachUrl = req['attachmentUrl'] ?? req['attachment_url'] ?? '';
      final attachName = req['attachmentName'] ?? req['attachment_name'] ?? '';
      if (attachUrl.toString().isNotEmpty) {
        sanitizedSigners['attachment'] = {
          'url': attachUrl,
          'name': attachName,
        };
      }

      final mapUrl = req['routeMapUrl'] ?? req['route_map_url'] ?? '';
      final bool isExpClaim = req['isExpenseClaim'] == true || req['is_expense_claim'] == true;

      final insertData = {
        'id': req['id'],
        'user_id': req['user_id'] ?? widget.profile['employeeId'],
        'full_name': req['fullName'] ?? req['full_name'],
        'faculty': req['faculty'],
        'department': req['department'] ?? widget.profile['department'] ?? appUserData['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์',
        'position': getHighestPosition(req['position'], widget.profile['positions']),
        'is_vacation': req['isVacation'] ?? req['is_vacation'] ?? false,
        'is_trip': req['isTrip'] ?? req['is_trip'] ?? false,
        'category': req['category'],
        'reason': req['reason'] ?? '',
        'location': req['location'] ?? '',
        'transport': req['transport'] ?? '',
        'license_plate': req['licensePlate'] ?? req['license_plate'] ?? '',
        'expense_items': req['expenseItems'] ?? req['expense_items'] ?? [],
        'total_expense': req['totalExpense'] ?? req['total_expense'] ?? 0,
        'start_date': req['start'] ?? req['start_date'],
        'end_date': req['end'] ?? req['end_date'],
        'days': req['days'],
        'contact': req['contact'] ?? '',
        'delegate': req['delegate'] ?? '',
        'last_start': req['lastStart'] ?? req['last_start'] ?? '-',
        'last_end': req['lastEnd'] ?? req['last_end'] ?? '-',
        'last_days': req['lastDays'] ?? req['last_days'] ?? '-',
        'current_stage': req['currentStage'] ?? req['current_stage'] ?? 0,
        'status': req['status'] ?? 'กำลังดำเนินการ',
        'signers': sanitizedSigners,
        'created_at': nowStr,
        'has_related_dept': req['hasRelatedDept'] ?? req['has_related_dept'] ?? false,
        'is_expense_claim': isExpClaim,
        'ref_document_title': req['refDocumentTitle'] ?? req['ref_document_title'] ?? '',
        'distance_km': req['distanceKm'] ?? req['distance_km'] ?? 0,
        'route_map_url': mapUrl.isNotEmpty ? mapUrl : attachUrl,
      };

      await supabase.from('leave_requests').insert(insertData);

      final localItem = Map<String, dynamic>.from(req);
      localItem['created_at'] = nowStr;
      localItem['fullName'] = req['fullName'] ?? req['full_name'];
      localItem['start'] = req['start'] ?? req['start_date'];
      localItem['end'] = req['end'] ?? req['end_date'];
      localItem['currentStage'] = req['currentStage'] ?? req['current_stage'] ?? 0;
      localItem['status'] = req['status'] ?? 'กำลังดำเนินการ';
      localItem['signers'] = sanitizedSigners;
      localItem['attachmentUrl'] = attachUrl;
      localItem['attachmentName'] = attachName;
      localItem['routeMapUrl'] = mapUrl;
      localItem['isTrip'] = req['isTrip'] ?? req['is_trip'] ?? false;
      localItem['isVacation'] = req['isVacation'] ?? req['is_vacation'] ?? false;
      localItem['isExpenseClaim'] = isExpClaim;
      localItem['is_expense_claim'] = isExpClaim;
      localItem['projectFundingName'] = req['projectFundingName'] ?? '';

      globalLeaveRequests.removeWhere((item) => item['id'] == req['id']);
      globalLeaveRequests.insert(0, localItem);

      await SupabaseDataService.fetchAllLeaveRequests();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการส่งข้อมูล: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final myFullName = '${widget.profile['title']} ${widget.profile['firstName']} ${widget.profile['lastName']}'.trim();
    final myEmpId = (widget.profile['employeeId'] ?? widget.profile['id'] ?? '').toString();
    final myRole = widget.profile['role'] ?? 'อาจารย์';
    final userStageGeneral = _getRoleStage(myRole, isTrip: false);
    final userStageTrip = _getRoleStage(myRole, isTrip: true);

    final bool canApprove = userStageGeneral != -1 || userStageTrip != -1;

    final myHistory = globalLeaveRequests.where((req) {
      final reqFullName = (req['fullName'] ?? req['full_name'] ?? '').toString().trim();
      final reqUserId = (req['user_id'] ?? req['userId'] ?? '').toString();
      if (reqFullName.isNotEmpty && reqFullName == myFullName) return true;
      if (reqUserId.isNotEmpty && reqUserId == myEmpId) return true;
      return false;
    }).toList();

    final pendingForMe = globalLeaveRequests.where((req) {
      final status = (req['status'] ?? '').toString();
      if (status != 'กำลังดำเนินการ') return false;
      if (myRole == 'admin') return true;
      final bool isTrip = req['isTrip'] == true || req['is_trip'] == true;
      if (isTrip) {
        return myRole == 'เจ้าหน้าที่';
      }
      final currentStage = req['currentStage'] ?? req['current_stage'] ?? 0;
      return currentStage == userStageGeneral;
    }).toList();

    // 📌 [ข้อที่ 1 แก้ไข] เช็กรายการที่เคยพิจารณาอนุมัติหรือยกเลิกแล้วให้แสดงตรงตามจริง
    final approvedByMe = globalLeaveRequests.where((req) {
      final status = (req['status'] ?? '').toString();
      final int currentStage = int.tryParse((req['currentStage'] ?? req['current_stage'] ?? 0).toString()) ?? 0;
      final bool isTrip = req['isTrip'] == true || req['is_trip'] == true;
      final int userStage = _getRoleStage(myRole, isTrip: isTrip);

      if (myRole == 'เจ้าหน้าที่' && (currentStage > 0 || status != 'กำลังดำเนินการ')) {
        return true;
      }

      final signers = req['signers'] as Map<dynamic, dynamic>? ?? {};
      if (signers.isEmpty) return false;

      final myName = '${widget.profile['title'] ?? ''} ${widget.profile['firstName'] ?? ''} ${widget.profile['lastName'] ?? ''}'.trim();

      for (var val in signers.values) {
        if (val is Map) {
          final signerName = (val['name'] ?? '').toString();
          final signerPos = (val['position'] ?? '').toString();
          if (myName.isNotEmpty && signerName.contains(myName)) return true;
          if (myRole.isNotEmpty && signerPos.contains(myRole)) return true;
        }
      }

      return signers.containsKey(userStage.toString()) || signers.containsKey(userStage);
    }).toList();

    final accum = widget.stats['vacation_accumulated'] ?? 0;
    final quota = widget.stats['vacation_quota'] ?? 10;
    final used = widget.stats['vacation_used'] ?? 0;
    final int vacationRemaining = (accum + quota) - used;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('ระบบจัดการการลาและไปราชการ', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
              const SizedBox(height: 2),
              const Text('เลือกแบบคำร้อง ตรวจสอบประวัติ และติดตามสถานะการอนุมัติ', style: TextStyle(color: Colors.grey, fontSize: 13)),
              const SizedBox(height: 14),

              if (canApprove) ...[
                _RoleActionCard(
                  title: myRole == 'เจ้าหน้าที่' ? 'ตรวจสอบและจัดการคำขอไปราชการ/การลา' : 'พิจารณาอนุมัติคำขอ',
                  desc: myRole == 'เจ้าหน้าที่'
                      ? 'ตรวจสอบเอกสาร แก้ไขงบประมาณ พิมพ์เอกสารเสนอ และบันทึกยืนยันความคืบหน้า'
                      : 'ตรวจสอบเอกสาร และลงนามพิจารณาอนุมัติคำร้องตามสายงาน',
                  icon: Icons.verified_user_rounded,
                  accentColor: const Color(0xFF1B5E20),
                  roleBadge: 'สิทธิ์ผู้มีอำนาจอนุมัติ/เจ้าหน้าที่',
                  statusBadge: pendingForMe.isNotEmpty ? 'รอดำเนินการ ${pendingForMe.length}' : 'ไม่มีงานค้าง',
                  watermarkIcon: Icons.verified_user_outlined,
                  onTap: () {
                    Navigator.push(
                      context,
                      createModernRoute(
                        LeaveApprovalPage(
                          profile: widget.profile,
                          stats: widget.stats,
                          userRole: myRole,
                          getStageName: _getStageName,
                          getRoleStage: _getRoleStage,
                          onActionDone: () => setState(() {}),
                        ),
                      ),
                    ).then((_) => setState(() {}));
                  },
                ),
                const SizedBox(height: 12),

                _RoleActionCard(
                  title: 'ประวัติการพิจารณาอนุมัติคำร้อง',
                  desc: 'ดูรายการคำร้องและบันทึกข้อความที่คุณเคยพิจารณาลงนามแล้ว',
                  icon: Icons.fact_check_rounded,
                  accentColor: const Color(0xFF0F766E),
                  roleBadge: 'ประวัติการลงนาม',
                  statusBadge: '${approvedByMe.length} รายการ',
                  watermarkIcon: Icons.history_edu_rounded,
                  onTap: () {
                    Navigator.push(
                      context,
                      createModernRoute(
                        ApprovalHistoryPage(
                          profile: widget.profile,
                          stats: widget.stats,
                          approvedList: approvedByMe,
                        ),
                      ),
                    ).then((_) => setState(() {}));
                  },
                ),
                const SizedBox(height: 12),
              ],

              // 1. ไปราชการ (ไม่เบิกงบ)
              _AnimatedMenuCard(
                title: 'ขออนุมัติไปราชการ (โดยไม่เบิกค่าใช้จ่าย)',
                desc: 'ขออนุมัติเดินทางไปราชการตามแบบฟอร์ม CPRU-001 (อาจารย์กรอกและส่งตรงถึงเจ้าหน้าที่)',
                icon: Icons.flight_takeoff_rounded,
                color: const Color(0xFF1D4ED8),
                badge: 'แบบ CPRU-001',
                onTap: () {
                  Navigator.push(
                    context,
                    createModernRoute(
                      OfficialTripPage(
                        profile: widget.profile,
                        stats: widget.stats,
                        isWithExpense: false,
                        onSubmit: _submitRequestToDb,
                      ),
                    ),
                  ).then((_) => setState(() {}));
                },
              ),
              const SizedBox(height: 12),

              // 2. ไปราชการ (เบิกงบ)
              _AnimatedMenuCard(
                title: 'ขออนุมัติไปราชการ (โดยเบิกค่าใช้จ่าย)',
                desc: 'ขออนุมัติเดินทางไปราชการพร้อมจัดทำตารางค่าใช้จ่ายรายคน (ส่งตรงถึงเจ้าหน้าที่ตรวจสอบและพิมพ์เสนอ)',
                icon: Icons.monetization_on_outlined,
                color: const Color(0xFF15803D),
                badge: 'แบบ CPRU-001',
                onTap: () {
                  Navigator.push(
                    context,
                    createModernRoute(
                      OfficialTripPage(
                        profile: widget.profile,
                        stats: widget.stats,
                        isWithExpense: true,
                        onSubmit: _submitRequestToDb,
                      ),
                    ),
                  ).then((_) => setState(() {}));
                },
              ),
              const SizedBox(height: 12),

              // 3. แบบใบลาป่วย ลากิจส่วนตัว
              _AnimatedMenuCard(
                title: 'แบบใบลาป่วย ลากิจส่วนตัว',
                desc: 'ยื่นใบลาป่วยหรือลากิจส่วนตัว แนบใบรับรองแพทย์ พร้อมตารางสถิติ 7 คอลัมน์',
                icon: Icons.sick_outlined,
                color: Colors.orange.shade800,
                badge: 'ลาป่วย / ลากิจ',
                onTap: () {
                  Navigator.push(
                    context,
                    createModernRoute(
                      SickOrPersonalLeavePage(
                        profile: widget.profile,
                        stats: widget.stats,
                        initialCategory: 'ลาป่วย',
                        onSubmit: _submitRequestToDb,
                      ),
                    ),
                  ).then((_) => setState(() {}));
                },
              ),
              const SizedBox(height: 12),

              // 4. แบบใบลาพักผ่อน
              _AnimatedMenuCard(
                title: 'แบบใบลาพักผ่อน',
                desc: 'ยื่นขอลาพักผ่อนประจำปี (วันลาพักผ่อนคงเหลือ $vacationRemaining วันทำการ)',
                icon: Icons.beach_access_rounded,
                color: Colors.teal.shade800,
                badge: 'เหลือ $vacationRemaining วัน',
                onTap: () {
                  Navigator.push(
                    context,
                    createModernRoute(
                      VacationLeavePage(
                        profile: widget.profile,
                        stats: widget.stats,
                        onSubmit: _submitRequestToDb,
                      ),
                    ),
                  ).then((_) => setState(() {}));
                },
              ),
              const SizedBox(height: 12),

              // 5. ประวัติคำขอ
              _AnimatedMenuCard(
                title: 'ประวัติการลาและติดตามสถานะคำร้อง',
                desc: 'ตรวจสอบประวัติคำขอ ดูลำดับขั้นเอกสาร พิมพ์ PDF และยกเลิกคำขอ',
                icon: Icons.history_edu_rounded,
                color: Colors.blueGrey.shade800,
                badge: '${myHistory.length} รายการ',
                onTap: () {
                  Navigator.push(
                    context,
                    createModernRoute(
                      MyLeaveHistoryPage(
                        profile: widget.profile,
                        stats: widget.stats,
                        history: myHistory,
                        getStageName: _getStageName,
                        onRefresh: () => setState(() {}),
                      ),
                    ),
                  ).then((_) => setState(() {}));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LeaveApprovalPage extends StatefulWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic> stats;
  final String userRole;
  final String Function(int, {bool isTrip}) getStageName;
  final int Function(String, {bool isTrip}) getRoleStage;
  final VoidCallback onActionDone;

  const LeaveApprovalPage({
    super.key,
    required this.profile,
    required this.stats,
    required this.userRole,
    required this.getStageName,
    required this.getRoleStage,
    required this.onActionDone,
  });

  @override
  State<LeaveApprovalPage> createState() => _LeaveApprovalPageState();
}

class _LeaveApprovalPageState extends State<LeaveApprovalPage> {
  // 📌 เปิดหน้าแบบฟอร์มกรอกข้อมูลฉบับเต็ม (พร้อม Live Preview ด้านขวา) สำหรับทุกประเภทคำขอ
  void _openStaffEditDialog(Map<String, dynamic> req) {
    final String category = (req['category'] ?? '').toString();
    final bool isTrip = req['isTrip'] == true || req['is_trip'] == true || category.contains('ราชการ');
    final bool isVacation = req['isVacation'] == true || req['is_vacation'] == true || category == 'ลาพักผ่อน';

    if (isTrip) {
      final bool isWithExpense = !category.contains('ไม่เบิก') &&
          ((req['isExpenseClaim'] == true) ||
           (req['is_expense_claim'] == true) ||
           category.contains('เบิกค่าใช้จ่าย'));

      Navigator.push(
        context,
        createModernRoute(
          OfficialTripPage(
            profile: widget.profile,
            stats: widget.stats,
            isWithExpense: isWithExpense,
            editingRequest: req,
            onSubmit: (updatedReq) async {
              Map<String, dynamic> updatedSigners = {};
              if (req['signers'] is Map) {
                (req['signers'] as Map).forEach((k, v) => updatedSigners[k.toString()] = v);
              }
              final newAttachUrl = (updatedReq['attachmentUrl'] ?? '').toString().trim();
              final newAttachName = (updatedReq['attachmentName'] ?? '').toString().trim();
              if (newAttachUrl.isNotEmpty) {
                updatedSigners['attachment'] = {
                  'url': newAttachUrl,
                  'name': newAttachName.isNotEmpty ? newAttachName : 'เอกสารแนบ',
                };
              } else {
                updatedSigners.remove('attachment');
              }

              await supabase.from('leave_requests').update({
                'reason': updatedReq['reason'],
                'location': updatedReq['location'],
                'start_date': updatedReq['start'],
                'end_date': updatedReq['end'],
                'days': updatedReq['days'],
                'transport': updatedReq['transport'],
                'license_plate': updatedReq['licensePlate'],
                'expense_items': updatedReq['expenseItems'],
                'total_expense': updatedReq['totalExpense'],
                'budget_source_type': updatedReq['budgetSourceType'],
                'fiscal_year': updatedReq['fiscalYear'],
                'distance_km': updatedReq['distanceKm'] ?? 0,
                'route_map_url': updatedReq['routeMapUrl'],
                'ref_document_title': updatedReq['refDocumentTitle'],
                'signers': updatedSigners,
              }).eq('id', req['id']);

              await SupabaseDataService.fetchAllLeaveRequests();
              widget.onActionDone();
              if (mounted) setState(() {});
              showAppSnackBar(context, message: 'บันทึกการแก้ไขข้อมูลไปราชการเรียบร้อยแล้ว');
            },
          ),
        ),
      );
    } else if (isVacation) {
      Navigator.push(
        context,
        createModernRoute(
          VacationLeavePage(
            profile: widget.profile,
            stats: widget.stats,
            editingRequest: req,
            onSubmit: (updatedReq) async {
              await supabase.from('leave_requests').update({
                'start_date': updatedReq['start'],
                'end_date': updatedReq['end'],
                'days': updatedReq['days'],
                'contact': updatedReq['contact'],
                'delegate': updatedReq['delegate'],
              }).eq('id', req['id']);

              await SupabaseDataService.fetchAllLeaveRequests();
              widget.onActionDone();
              if (mounted) setState(() {});
              showAppSnackBar(context, message: 'บันทึกการแก้ไขใบลาพักผ่อนเรียบร้อยแล้ว');
            },
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        createModernRoute(
          SickOrPersonalLeavePage(
            profile: widget.profile,
            stats: widget.stats,
            initialCategory: category == 'ลากิจส่วนตัว' ? 'ลากิจส่วนตัว' : 'ลาป่วย',
            editingRequest: req,
            onSubmit: (updatedReq) async {
              Map<String, dynamic> updatedSigners = {};
              if (req['signers'] is Map) {
                (req['signers'] as Map).forEach((k, v) => updatedSigners[k.toString()] = v);
              }
              final newAttachUrl = (updatedReq['attachmentUrl'] ?? '').toString().trim();
              final newAttachName = (updatedReq['attachmentName'] ?? '').toString().trim();
              if (newAttachUrl.isNotEmpty) {
                updatedSigners['attachment'] = {
                  'url': newAttachUrl,
                  'name': newAttachName.isNotEmpty ? newAttachName : 'เอกสารแนบ',
                };
              } else {
                updatedSigners.remove('attachment');
              }

              await supabase.from('leave_requests').update({
                'category': updatedReq['category'],
                'reason': updatedReq['reason'],
                'start_date': updatedReq['start'],
                'end_date': updatedReq['end'],
                'days': updatedReq['days'],
                'contact': updatedReq['contact'],
                'delegate': updatedReq['delegate'],
                'route_map_url': newAttachUrl,
                'signers': updatedSigners,
              }).eq('id', req['id']);

              await SupabaseDataService.fetchAllLeaveRequests();
              widget.onActionDone();
              if (mounted) setState(() {});
              showAppSnackBar(context, message: 'บันทึกการแก้ไขข้อมูลใบลาเรียบร้อยแล้ว');
            },
          ),
        ),
      );
    }
  }

  Future<void> _cancelRequestByStaff(Map<String, dynamic> req) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('ยืนยันยกเลิกคำขอ'),
        content: Text('คุณต้องการยกเลิกคำขอ "${req['category']}" ของ "${req['fullName'] ?? req['full_name']}" ใช่หรือไม่?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ไม่ยกเลิก', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ยืนยันยกเลิกคำขอ'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final now = DateTime.now();
    Map<String, dynamic> rawSigners = {};
    if (req['signers'] != null && req['signers'] is Map) {
      (req['signers'] as Map).forEach((k, v) => rawSigners[k.toString()] = v);
    }
    rawSigners['0'] = {
      'name': '${widget.profile['title'] ?? ''} ${widget.profile['firstName'] ?? ''} ${widget.profile['lastName'] ?? ''}'.trim(),
      'position': widget.profile['role'] ?? 'เจ้าหน้าที่',
      'date': formatThaiDateTime(now),
      'action': 'ยกเลิกคำขอ',
    };

    await supabase.from('leave_requests').update({
      'status': 'ยกเลิกแล้ว',
      'current_stage': 5,
      'signers': rawSigners,
    }).eq('id', req['id']);

    req['status'] = 'ยกเลิกแล้ว';
    req['current_stage'] = 5;
    req['signers'] = rawSigners;
    await SupabaseDataService.fetchAllLeaveRequests();
    widget.onActionDone();
    if (!mounted) return;
    setState(() {});
    showAppSnackBar(context, message: 'ยกเลิกคำขอเรียบร้อยแล้ว');
  }

  Future<void> _advanceTripProgress(Map<String, dynamic> req) async {
    final int currentStage = req['currentStage'] ?? req['current_stage'] ?? 0;
    int nextStage = currentStage + 1;
    String nextStatus = 'กำลังดำเนินการ';

    final now = DateTime.now();
    final signDateTime = formatThaiDateTime(now);
    final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    Map<String, dynamic> rawSigners = {};
    if (req['signers'] != null && req['signers'] is Map) {
      (req['signers'] as Map).forEach((k, v) => rawSigners[k.toString()] = v);
    }

    if (currentStage == 0) {
      rawSigners['0'] = {
        'name': '${widget.profile['title'] ?? ''} ${widget.profile['firstName'] ?? ''} ${widget.profile['lastName'] ?? ''}'.trim(),
        'position': 'เจ้าหน้าที่บริหารงานทั่วไป',
        'date': signDateTime,
        'time': timeStr,
      };
      nextStage = 1;
    } else if (currentStage == 1) {
      rawSigners['1'] = {
        'name': 'ผู้ช่วยศาสตราจารย์ ดร.สิริศักดิ์ อาจวิชัย',
        'position': 'คณบดีคณะศิลปศาสตร์และวิทยาศาสตร์',
        'date': signDateTime,
        'time': timeStr,
      };
      nextStage = 2;
    } else if (currentStage == 2) {
      rawSigners['2'] = {
        'name': 'ผู้ช่วยศาสตราจารย์ ดร.ฉัตรณรงค์ศักดิ์ สุธรรมดี',
        'position': 'รองอธิการบดีฝ่ายวิชาการ ปฏิบัติราชการแทน อธิการบดี',
        'date': signDateTime,
        'time': timeStr,
      };
      nextStage = 4;
      nextStatus = 'อนุมัติเรียบร้อย';
    }

    await supabase.from('leave_requests').update({
      'current_stage': nextStage,
      'status': nextStatus,
      'signers': rawSigners,
    }).eq('id', req['id']);

    req['current_stage'] = nextStage;
    req['status'] = nextStatus;
    req['signers'] = rawSigners;

    await SupabaseDataService.fetchAllLeaveRequests();
    widget.onActionDone();
    if (!mounted) return;
    setState(() {});
    showAppSnackBar(context, message: 'บันทึกความคืบหน้า: ${widget.getStageName(nextStage, isTrip: true)}');
  }

  @override
  Widget build(BuildContext context) {
    final pendingList = globalLeaveRequests.where((req) {
      final status = (req['status'] ?? '').toString();
      if (status != 'กำลังดำเนินการ') return false;
      if (widget.userRole == 'admin') return true;
      final bool isTrip = req['isTrip'] == true || req['is_trip'] == true;
      if (isTrip) {
        return widget.userRole == 'เจ้าหน้าที่';
      }
      final int userStage = widget.getRoleStage(widget.userRole, isTrip: isTrip);
      final currentStage = req['currentStage'] ?? req['current_stage'] ?? 0;
      return currentStage == userStage;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: buildCustomFormAppBar(
        context: context,
        title: 'ตรวจสอบและจัดการคำขอ (${widget.profile['role']})',
        subtitle: 'ตรวจสอบเอกสาร แก้ไขงบประมาณ พิมพ์เสนอ และยืนยันความคืบหน้า',
        icon: Icons.verified_user_outlined,
        gradientColors: const [Color(0xFF1B5E20), Color(0xFF2E7D32)],
        badgeText: 'รอดำเนินการ',
      ),
      body: pendingList.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_outline, size: 52, color: Colors.green.shade400),
                  const SizedBox(height: 12),
                  Text(
                    'ไม่มีรายการคำร้องที่รอดำเนินการในขณะนี้ (${widget.profile['role']})',
                    style: const TextStyle(color: Colors.grey, fontSize: 14),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(18),
              itemCount: pendingList.length,
              itemBuilder: (context, index) {
                final req = pendingList[index];
                return _buildPendingCard(req);
              },
            ),
    );
  }

  Widget _buildPendingCard(Map<String, dynamic> req) {
    final days = int.tryParse((req['days'] ?? 0).toString()) ?? 0;
    final bool isTrip = req['isTrip'] == true || req['is_trip'] == true;
    final String category = (req['category'] ?? '').toString();
    
    final bool isTripWithExpense = !category.contains('ไม่เบิก') &&
        ((req['isExpenseClaim'] == true) || 
         (req['is_expense_claim'] == true) || 
         category.contains('เบิกค่าใช้จ่าย'));

    final String fullName = (req['fullName'] ?? req['full_name'] ?? '').toString();
    final String faculty = (req['faculty'] ?? '').toString();
    final String start = (req['start'] ?? req['start_date'] ?? '').toString();
    final String end = (req['end'] ?? req['end_date'] ?? '').toString();
    final int currentStage = req['currentStage'] ?? req['current_stage'] ?? 0;

    final rawSigners = (req['signers'] as Map<dynamic, dynamic>?) ?? {};
    final attachUrl = (rawSigners['attachment']?['url'] ?? req['attachmentUrl'] ?? (!isTrip ? req['route_map_url'] : '') ?? '').toString().trim();
    final attachName = (rawSigners['attachment']?['name'] ?? req['attachmentName'] ?? 'เอกสารหลักฐานแนบ').toString();
    final mapUrl = (req['route_map_url'] ?? '').toString().trim();

    // ✅ โค้ดใหม่ (ตรวจสอบความยาว List ก่อนดึงข้อมูล)
String projectFundingName = (req['projectFundingName'] ?? '').toString().trim();
final rawExpList = req['expense_items'] ?? req['expenseItems'];
if (projectFundingName.isEmpty && rawExpList is List) {
  for (final item in rawExpList) {
    if (item is Map && item['__meta__'] is Map) {
      projectFundingName = (item['__meta__']['projectFundingName'] ?? '').toString().trim();
    }
  }
}

    String mainActionBtnText = '';
    if (isTrip && widget.userRole == 'เจ้าหน้าที่') {
      if (currentStage == 0) {
        mainActionBtnText = 'ยืนยัน: พิมพ์ส่งเสนอคณบดีแล้ว';
      } else if (currentStage == 1) {
        mainActionBtnText = 'ยืนยัน: คณบดีลงนามแล้ว (ส่งต่อมหาวิทยาลัย)';
      } else {
        mainActionBtnText = 'ยืนยัน: อธิการบดีอนุมัติแล้ว (เสร็จสิ้น)';
      }
    } else if (!isTrip) {
      mainActionBtnText = currentStage == 3 ? 'อนุมัติขั้นสุดท้าย (คณบดี)' : 'อนุมัติและส่งต่อ';
    }

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.amber.shade300, width: 1.2),
          ),
          margin: const EdgeInsets.only(bottom: 14),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text('คำขอ: $category', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                    ),
                    Chip(
                      label: Text(widget.getStageName(currentStage, isTrip: isTrip), style: const TextStyle(fontSize: 11)),
                      backgroundColor: Colors.amber.shade100,
                    ),
                  ],
                ),
                const Divider(height: 18),
                Text('ผู้ขอ/ผู้เดินทาง: $fullName  |  สังกัด: $faculty'),
                Text('วันที่: $start ถึง $end (จำนวน $days วัน)'),
                if (isTrip) ...[
                  Text('สถานที่: ${req['location'] ?? ''}'),
                  Text('ยานพาหนะ: ${req['transport'] ?? ''}${(req['transport'] == 'รถยนต์ส่วนบุคคล' && (req['licensePlate'] ?? req['license_plate'] ?? '').toString().isNotEmpty) ? ' (ทะเบียน: ${req['licensePlate'] ?? req['license_plate']})' : ''}'),
                  if (isTripWithExpense) ...[
                    const SizedBox(height: 4),
                    Text('งบประมาณที่ขอเบิก: ${req['totalExpense'] ?? req['total_expense'] ?? 0} บาท', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                    if (projectFundingName.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.blue.shade200)),
                        child: Text(
                          '📌 ของบสนับสนุนจากโครงการ: $projectFundingName (จำนวน ${req['totalExpense'] ?? req['total_expense'] ?? 0} บาท)',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blue.shade900),
                        ),
                      ),
                    ],
                  ] else ...[
                    const SizedBox(height: 4),
                    const Text('งบประมาณที่ขอเบิก: 0 บาท (ไม่เบิกค่าใช้จ่าย)', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)),
                  ],
                  if (attachUrl.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.attach_file_rounded, size: 16, color: Colors.indigo),
                        const SizedBox(width: 4),
                        Text('เอกสารโครงการ/หนังสือเชิญ: $attachName', style: const TextStyle(color: Colors.indigo, fontWeight: FontWeight.bold, fontSize: 12.5)),
                      ],
                    ),
                  ],
                ] else ...[
                  if ((req['reason'] ?? '').toString().isNotEmpty)
                    Text('เหตุผล: ${req['reason']}'),
                  Text('ผู้รับมอบหมายหน้าที่แทน: ${req['delegate'] ?? ''}'),
                  if (attachUrl.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.attach_file_rounded, size: 16, color: Colors.deepOrange),
                        const SizedBox(width: 4),
                        Text('หลักฐานแนบ: $attachName', style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.bold, fontSize: 12.5)),
                      ],
                    ),
                  ],
                ],
                const SizedBox(height: 16),

                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (attachUrl.isNotEmpty)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isTrip ? Colors.indigo.shade50 : Colors.deepOrange.shade50,
                          foregroundColor: isTrip ? Colors.indigo.shade900 : Colors.deepOrange.shade900,
                          elevation: 0,
                          side: BorderSide(color: isTrip ? Colors.indigo.shade300 : Colors.deepOrange.shade300),
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: Text(isTrip ? 'ดูหนังสือเชิญ/โครงการ' : 'ดูหลักฐานแนบ (ใบรับรองแพทย์)'),
                        onPressed: () async {
                          final uri = Uri.parse(attachUrl);
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        },
                      ),

                    if (isTrip && mapUrl.isNotEmpty && mapUrl != attachUrl)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.teal.shade800),
                        icon: const Icon(Icons.map_outlined, size: 16),
                        label: const Text('ดูรูปแผนที่เส้นทาง'),
                        onPressed: () async {
                          await launchUrl(Uri.parse(mapUrl), mode: LaunchMode.externalApplication);
                        },
                      ),

                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF1B5E20),
                        side: const BorderSide(color: Color(0xFF1B5E20)),
                      ),
                      icon: const Icon(Icons.alt_route_rounded, size: 16),
                      label: const Text('ขั้นตอนเอกสาร'),
                      onPressed: () => showRequestTrackingDialog(context, req),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.print_outlined, size: 16),
                      label: const Text('พิมพ์/ดูเอกสาร PDF'),
                      onPressed: () => _openPdfPreview(req),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.blue.shade800,
                        side: BorderSide(color: Colors.blue.shade300),
                      ),
                      icon: const Icon(Icons.description_outlined, size: 16),
                      label: const Text('ส่งออก Word (.doc)'),
                      onPressed: () => exportRequestToWord(context, req),
                    ),
                    if (widget.userRole == 'เจ้าหน้าที่' || widget.userRole == 'admin')
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.teal.shade800, foregroundColor: Colors.white, elevation: 0),
                        icon: const Icon(Icons.edit_note, size: 16),
                        label: const Text('ตรวจสอบ/แก้ไขเอกสาร'),
                        onPressed: () => _openStaffEditDialog(req),
                      ),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('ยกเลิกคำขอ'),
                      onPressed: () => _cancelRequestByStaff(req),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (mainActionBtnText.isNotEmpty)
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1B5E20),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(mainActionBtnText, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                      onPressed: () {
                        if (isTrip && widget.userRole == 'เจ้าหน้าที่') {
                          _advanceTripProgress(req);
                        } else if (!isTrip) {
                          _approveLeaveRequest(req, days);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openPdfPreview(Map<String, dynamic> req) {
    final Map<int, Map<String, String>> safeSigners = {};
    if (req['signers'] != null) {
      (req['signers'] as Map).forEach((k, v) {
        final intKey = k is int ? k : (int.tryParse(k.toString()) ?? 0);
        safeSigners[intKey] = Map<String, String>.from(v as Map);
      });
    }

    final bool isTripReq = req['isTrip'] == true || req['is_trip'] == true;
    final String category = (req['category'] ?? '').toString();
    final bool isWithExp = !category.contains('ไม่เบิก') &&
        (category.contains('เบิกค่าใช้จ่าย') || 
         req['isExpenseClaim'] == true || 
         req['is_expense_claim'] == true);
                           
    final tripData = _prepareTripData(req);

    final rawSigners = (req['signers'] as Map<dynamic, dynamic>?) ?? {};
    final attachUrl = (rawSigners['attachment']?['url'] ?? req['attachmentUrl'] ?? (!isTripReq ? req['route_map_url'] : '') ?? '').toString().trim();
    
    final String startVal = (req['start'] ?? req['start_date'] ?? '').toString();
    final String endVal = (req['end'] ?? req['end_date'] ?? '').toString();

    Navigator.push(
      context,
      createModernRoute(
        PdfViewScreen(
          title: 'เอกสาร: ${req['fullName'] ?? req['full_name'] ?? ''}',
          builder: (format) {
            if (isTripReq) {
              if (isWithExp) {
                return buildTripWithExpensePdf(
                  format: format,
                  profile: widget.profile,
                  category: category,
                  reason: req['reason'] ?? '',
                  start: startVal,
                  end: endVal,
                  stats: widget.stats,
                  signers: safeSigners,
                  tripData: tripData,
                  attachmentUrl: attachUrl,
                );
              } else {
                return buildTripWithoutExpensePdf(
                  format: format,
                  profile: widget.profile,
                  category: category,
                  reason: req['reason'] ?? '',
                  start: startVal,
                  end: endVal,
                  stats: widget.stats,
                  signers: safeSigners,
                  tripData: tripData,
                  attachmentUrl: attachUrl,
                );
              }
            } else {
              return buildSafePdf(
                format: format,
                profile: widget.profile,
                isVacation: req['isVacation'] == true || req['is_vacation'] == true,
                category: category,
                reason: (req['reason'] ?? '').toString().isNotEmpty ? req['reason'] : '-',
                start: startVal.isNotEmpty ? startVal : '-',
                end: endVal.isNotEmpty ? endVal : '-',
                days: (req['days'] ?? '').toString().isNotEmpty ? req['days'].toString() : '-',
                lastStart: '-',
                lastEnd: '-',
                lastDays: '-',
                contact: (req['contact'] ?? '').toString().isNotEmpty ? req['contact'] : '-',
                delegate: (req['delegate'] ?? '').toString().isNotEmpty ? req['delegate'] : '-',
                stats: widget.stats,
                signers: safeSigners,
                attachmentUrl: attachUrl,
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _approveLeaveRequest(Map<String, dynamic> req, int days) async {
    final currentStage = req['currentStage'] ?? req['current_stage'] ?? 0;
    final approverName = '${widget.profile['title']} ${widget.profile['firstName']} ${widget.profile['lastName']}'.trim();
    final approverPosition = widget.profile['position'] ?? widget.profile['role'];

    Map<String, dynamic> rawSigners = {};
    if (req['signers'] != null && req['signers'] is Map) {
      (req['signers'] as Map).forEach((k, v) => rawSigners[k.toString()] = v);
    }

    rawSigners[currentStage.toString()] = {
      'name': approverName,
      'position': approverPosition,
      'date': formatThaiDate(DateTime.now()),
    };
    final nextStage = currentStage < 3 ? currentStage + 1 : 4;
    final nextStatus = currentStage == 3 ? 'อนุมัติเรียบร้อย' : 'กำลังดำเนินการ';

    await supabase.from('leave_requests').update({
      'current_stage': nextStage,
      'status': nextStatus,
      'signers': rawSigners,
    }).eq('id', req['id']);

    if (currentStage == 3) {
      final targetEmpId = req['user_id'] ?? appUserData['employeeId'];
      final isVac = req['isVacation'] == true || req['is_vacation'] == true;
      if (isVac) {
        final currentUsed = appLeaveStats['vacation_used'] as int;
        await supabase.from('leave_stats').update({'vacation_used': currentUsed + days}).eq('user_id', targetEmpId);
      } else if (req['category'] == 'ลาป่วย') {
        final cCount = appLeaveStats['sick_count'] as int;
        final cDays = appLeaveStats['sick_days'] as int;
        await supabase.from('leave_stats').update({'sick_count': cCount + 1, 'sick_days': cDays + days}).eq('user_id', targetEmpId);
      } else {
        final pCount = appLeaveStats['personal_count'] as int;
        final pDays = appLeaveStats['personal_days'] as int;
        await supabase.from('leave_stats').update({'personal_count': pCount + 1, 'personal_days': pDays + days}).eq('user_id', targetEmpId);
      }
      await SupabaseDataService.fetchUserProfile(targetEmpId);
    }

    await SupabaseDataService.fetchAllLeaveRequests();
    widget.onActionDone();
    if (!mounted) return;
    setState(() {});
    String nextRecipientMsg = widget.getStageName(nextStage, isTrip: false);
    if (nextStage == 1) {
      nextRecipientMsg = 'อนุมัติแล้ว -> ส่งต่อไปยังลำดับที่ 1: ประธานสาขาวิชา / ผู้ช่วยคณบดี';
    } else if (nextStage == 2) {
      nextRecipientMsg = 'อนุมัติแล้ว -> ส่งต่อไปยังลำดับที่ 2: รองคณบดี';
    } else if (nextStage == 3) {
      nextRecipientMsg = 'อนุมัติแล้ว -> ส่งต่อไปยังลำดับที่ 3: คณบดี (พิจารณาอนุมัติขั้นสุดท้าย)';
    } else if (nextStage == 4) {
      nextRecipientMsg = 'อนุมัติขั้นสุดท้ายเรียบร้อยแล้ว (คำขอเสร็จสมบูรณ์)';
    }
    showAppSnackBar(context, message: nextRecipientMsg);
  }
}

class ApprovalHistoryPage extends StatefulWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic> stats;
  final List<Map<String, dynamic>> approvedList;

  const ApprovalHistoryPage({
    super.key,
    required this.profile,
    required this.stats,
    required this.approvedList,
  });

  @override
  State<ApprovalHistoryPage> createState() => _ApprovalHistoryPageState();
}

class _ApprovalHistoryPageState extends State<ApprovalHistoryPage> {
  DateTime? filterStartDate;
  DateTime? filterEndDate;

  bool reqIsVacation(Map<String, dynamic> item) => item['isVacation'] == true || item['is_vacation'] == true;
  bool reqIsTrip(Map<String, dynamic> item) => item['isTrip'] == true || item['is_trip'] == true;

  @override
  Widget build(BuildContext context) {
    final filteredApprovedList = widget.approvedList.where((item) {
      if (filterStartDate == null && filterEndDate == null) return true;
      final itemStart = parseThaiDate(item['start'] ?? item['start_date']);
      if (itemStart == null) return true;

      if (filterStartDate != null && itemStart.isBefore(filterStartDate!)) {
        return false;
      }
      if (filterEndDate != null && itemStart.isAfter(filterEndDate!)) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: buildCustomFormAppBar(
        context: context,
        title: 'ประวัติการพิจารณาอนุมัติคำร้อง (${widget.profile['role']})',
        subtitle: 'รายการคำร้องและบันทึกข้อความที่คุณเคยพิจารณาลงนามแล้ว',
        icon: Icons.fact_check_outlined,
        gradientColors: const [Color(0xFF0F766E), Color(0xFF14B8A6)],
        badgeText: 'ประวัติอนุมัติ',
      ),
      body: Column(
        children: [
          Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 860),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.shade300),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      const Icon(Icons.filter_alt_outlined, color: Color(0xFF0F766E)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_today, size: 15),
                          label: Text(
                            filterStartDate == null ? 'ตั้งแต่วันที่' : formatThaiDate(filterStartDate),
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: filterStartDate ?? DateTime.now(),
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null) setState(() => filterStartDate = picked);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.event, size: 15),
                          label: Text(
                            filterEndDate == null ? 'ถึงวันที่' : formatThaiDate(filterEndDate),
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: filterEndDate ?? DateTime.now(),
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null) setState(() => filterEndDate = picked);
                          },
                        ),
                      ),
                      if (filterStartDate != null || filterEndDate != null) ...[
                        const SizedBox(width: 6),
                        IconButton(
                          icon: const Icon(Icons.clear, color: Colors.red, size: 20),
                          tooltip: 'ล้างการกรอง',
                          onPressed: () => setState(() {
                            filterStartDate = null;
                            filterEndDate = null;
                          }),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          Expanded(
            child: filteredApprovedList.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.history_toggle_off_rounded, size: 48, color: Colors.grey.shade400),
                        const SizedBox(height: 10),
                        const Text('ไม่พบประวัติการพิจารณาในช่วงเวลาที่เลือก', style: TextStyle(color: Colors.grey, fontSize: 14)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(18),
                    itemCount: filteredApprovedList.length,
                    itemBuilder: (context, index) {
                      final req = filteredApprovedList[index];
                      final String fullName = (req['fullName'] ?? req['full_name'] ?? '').toString();
                      final String category = (req['category'] ?? '').toString();
                      final String start = (req['start'] ?? req['start_date'] ?? '').toString();
                      final end = (req['end'] ?? req['end_date'] ?? '').toString();
                      final String days = (req['days'] ?? '').toString();
                      final String faculty = (req['faculty'] ?? '').toString();
                      final String status = (req['status'] ?? 'ดำเนินการแล้ว').toString();

                      final rawSigners = (req['signers'] as Map<dynamic, dynamic>?) ?? {};
                      final bool isTripReq = reqIsTrip(req);
                      final attachUrl = (rawSigners['attachment']?['url'] ?? req['attachmentUrl'] ?? (!isTripReq ? req['route_map_url'] : '') ?? '').toString().trim();

                      return Center(
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: Card(
                            elevation: 0,
                            color: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(color: Colors.grey.shade200),
                            ),
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '$category - $fullName',
                                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: status == 'อนุมัติเรียบร้อย' ? Colors.green.shade50 : Colors.blueGrey.shade50,
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: status == 'อนุมัติเรียบร้อย' ? Colors.green.shade300 : Colors.blueGrey.shade300),
                                              ),
                                              child: Text(
                                                status,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: status == 'อนุมัติเรียบร้อย' ? Colors.green.shade900 : Colors.blueGrey.shade900,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text('ช่วงเวลา: $start ถึง $end ($days วัน)', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                        Text('สังกัด: $faculty', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  if (attachUrl.isNotEmpty) ...[
                                    IconButton(
                                      icon: const Icon(Icons.attach_file_rounded, color: Colors.deepOrange, size: 20),
                                      tooltip: 'ดูหลักฐานแนบ (ใบรับรองแพทย์)',
                                      onPressed: () async {
                                        await launchUrl(Uri.parse(attachUrl), mode: LaunchMode.externalApplication);
                                      },
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF1B5E20),
                                      side: const BorderSide(color: Color(0xFF1B5E20)),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    ),
                                    icon: const Icon(Icons.alt_route_rounded, size: 15),
                                    label: const Text('ขั้นตอนเอกสาร', style: TextStyle(fontSize: 12)),
                                    onPressed: () => showRequestTrackingDialog(context, req),
                                  ),
                                  const SizedBox(width: 6),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.blue.shade800,
                                      side: BorderSide(color: Colors.blue.shade300),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    ),
                                    icon: const Icon(Icons.description_outlined, size: 16),
                                    label: const Text('Word', style: TextStyle(fontSize: 12)),
                                    onPressed: () => exportRequestToWord(context, req),
                                  ),
                                  const SizedBox(width: 6),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF1B5E20),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    ),
                                    icon: const Icon(Icons.picture_as_pdf, size: 16),
                                    label: const Text('ดู PDF', style: TextStyle(fontSize: 12)),
                                    onPressed: () {
                                      final Map<int, Map<String, String>> safeSigners = {};
                                      if (req['signers'] != null) {
                                        (req['signers'] as Map).forEach((k, v) {
                                          final intKey = k is int ? k : (int.tryParse(k.toString()) ?? 0);
                                          safeSigners[intKey] = Map<String, String>.from(v as Map);
                                        });
                                      }

                                      final bool isWithExp = !category.contains('ไม่เบิก') &&
                                          (category.contains('เบิกค่าใช้จ่าย') || 
                                           req['isExpenseClaim'] == true || 
                                           req['is_expense_claim'] == true);
                                                             
                                      final tripData = _prepareTripData(req);

                                      Navigator.push(
                                        context,
                                        createModernRoute(
                                          PdfViewScreen(
                                            title: 'เอกสาร: $fullName',
                                            builder: (format) {
                                              if (isTripReq) {
                                                if (isWithExp) {
                                                  return buildTripWithExpensePdf(
                                                    format: format,
                                                    profile: widget.profile,
                                                    category: category,
                                                    reason: req['reason'] ?? '',
                                                    start: start,
                                                    end: end,
                                                    stats: widget.stats,
                                                    signers: safeSigners,
                                                    tripData: tripData,
                                                    attachmentUrl: attachUrl,
                                                  );
                                                } else {
                                                  return buildTripWithoutExpensePdf(
                                                    format: format,
                                                    profile: widget.profile,
                                                    category: category,
                                                    reason: req['reason'] ?? '',
                                                    start: start,
                                                    end: end,
                                                    stats: widget.stats,
                                                    signers: safeSigners,
                                                    tripData: tripData,
                                                    attachmentUrl: attachUrl,
                                                  );
                                                }
                                              } else {
                                                return buildSafePdf(
                                                  format: format,
                                                  profile: widget.profile,
                                                  isVacation: reqIsVacation(req),
                                                  category: category,
                                                  reason: (req['reason'] ?? '').toString().isNotEmpty ? req['reason'] : '-',
                                                  start: start.isNotEmpty ? start : '-',
                                                  end: end.isNotEmpty ? end : '-',
                                                  days: days.isNotEmpty ? days : '-',
                                                  lastStart: '-',
                                                  lastEnd: '-',
                                                  lastDays: '-',
                                                  contact: (req['contact'] ?? '').toString().isNotEmpty ? req['contact'] : '-',
                                                  delegate: (req['delegate'] ?? '').toString().isNotEmpty ? req['delegate'] : '-',
                                                  stats: widget.stats,
                                                  signers: safeSigners,
                                                  attachmentUrl: attachUrl,
                                                );
                                              }
                                            },
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class MyLeaveHistoryPage extends StatefulWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic> stats;
  final List<Map<String, dynamic>> history;
  final String Function(int, {bool isTrip}) getStageName;
  final VoidCallback onRefresh;

  const MyLeaveHistoryPage({
    super.key,
    required this.profile,
    required this.stats,
    required this.history,
    required this.getStageName,
    required this.onRefresh,
  });

  @override
  State<MyLeaveHistoryPage> createState() => _MyLeaveHistoryPageState();
}

class _MyLeaveHistoryPageState extends State<MyLeaveHistoryPage> {
  DateTime? filterStartDate;
  DateTime? filterEndDate;

  void _showTrackingDialog(Map<String, dynamic> item) {
    final int currentStage = int.tryParse((item['currentStage'] ?? item['current_stage'] ?? 0).toString()) ?? 0;
    final bool isTrip = item['isTrip'] == true || item['is_trip'] == true;
    final String status = (item['status'] ?? '').toString();
    final bool isApproved = status == 'อนุมัติเรียบร้อย' || status.contains('อนุมัติเรียบร้อย');
    final bool isCancelled = status == 'ยกเลิกแล้ว' || status == 'ไม่อนุมัติ';
    final rawSigners = (item['signers'] as Map<dynamic, dynamic>?) ?? {};

    final submitTimeText = formatSubmissionDateTime(item['created_at'], item['id']);
    final fullName = (item['fullName'] ?? item['full_name'] ?? '').toString();

    final bool hasSigner0 = rawSigners.containsKey('0') || rawSigners.containsKey(0);
    final bool hasSigner1 = rawSigners.containsKey('1') || rawSigners.containsKey(1);
    final bool hasSigner2 = rawSigners.containsKey('2') || rawSigners.containsKey(2);
    final bool hasSigner3 = rawSigners.containsKey('3') || rawSigners.containsKey(3);

    final steps = isTrip
        ? [
            {
              'title': '1. อาจารย์ยื่นคำขอไปราชการ (CPRU-001)',
              'desc': 'ผู้เดินทางกรอกข้อมูลครบถ้วนและส่งคำขอตรงถึงเจ้าหน้าที่',
              'signer': 'ยื่นโดย: $fullName${submitTimeText.isNotEmpty ? ' • $submitTimeText' : ''}',
              'isDone': true,
              'isActive': false,
            },
            {
              'title': '2. เจ้าหน้าที่บริหารงานทั่วไป ตรวจสอบ/พิมพ์เอกสาร',
              'desc': 'ตรวจสอบงบประมาณ พิมพ์เอกสารจริง และนำเสนอผู้บริหารตามลำดับ',
              'signer': hasSigner0
                  ? (isCancelled && (rawSigners['0'] ?? rawSigners[0])['action'] == 'ยกเลิกคำขอ'
                      ? 'ยกเลิกคำขอโดย: ${(rawSigners['0'] ?? rawSigners[0])['name']}'
                      : 'ตรวจสอบและเสนอเรื่องโดย: ${(rawSigners['0'] ?? rawSigners[0])['name']} (${(rawSigners['0'] ?? rawSigners[0])['date'] ?? ''})')
                  : (isCancelled ? 'คำขอถูกยกเลิกแล้ว' : 'รอเจ้าหน้าที่ตรวจสอบและพิมพ์เอกสาร'),
              'isDone': (!isCancelled && currentStage > 0) || isApproved || (hasSigner0 && !isCancelled),
              'isActive': !isCancelled && currentStage == 0 && !isApproved,
            },
            {
              'title': '3. คณบดีคณะศิลปศาสตร์และวิทยาศาสตร์ ลงนามเห็นชอบ',
              'desc': 'ผู้บังคับบัญชาตามสายงานลงนามในเอกสารจริง',
              'signer': hasSigner1
                  ? 'เห็นชอบแล้วโดย: ${(rawSigners['1'] ?? rawSigners[1])['name']} (${(rawSigners['1'] ?? rawSigners[1])['date'] ?? ''})'
                  : (isCancelled ? 'ยกเลิกคำขอ' : 'รอนำเสนอคณบดีให้ความเห็นชอบ'),
              'isDone': (!isCancelled && currentStage > 1) || isApproved || hasSigner1,
              'isActive': !isCancelled && currentStage == 1 && !isApproved,
            },
            {
              'title': '4. อธิการบดี / รองอธิการบดี ลงนามอนุมัติคำสั่ง',
              'desc': 'ผู้มีอำนาจสั่งการลงนามอนุมัติคำสั่งเดินทางไปราชการ',
              'signer': isApproved || (!isCancelled && currentStage == 4)
                  ? 'อนุมัติเรียบร้อยแล้วโดย: ${(rawSigners['2'] ?? rawSigners[2] ?? {})['name'] ?? 'ผู้ช่วยศาสตราจารย์ ดร.ฉัตรณรงค์ศักดิ์ สุธรรมดี'}'
                  : (isCancelled ? 'คำขอนี้ถูกยกเลิกแล้ว' : 'รอนำเสนอผู้มีอำนาจสั่งการลงนามอนุมัติ'),
              'isDone': isApproved || (!isCancelled && currentStage == 4),
              'isActive': !isCancelled && currentStage == 2 && !isApproved,
            },
          ]
        : [
            {
              'title': '1. ยื่นคำขอลา',
              'desc': 'ผู้ขอส่งใบลาเข้าสู่ระบบ',
              'signer': 'ยื่นโดย: $fullName${submitTimeText.isNotEmpty ? ' ($submitTimeText)' : ''}',
              'isDone': true,
              'isActive': false,
            },
            {
              'title': '2. เจ้าหน้าที่ธุรการ/งานบุคคล',
              'desc': 'ตรวจสอบเอกสารและโควตาวันลา',
              'signer': hasSigner0 ? 'ดำเนินการโดย: ${(rawSigners['0'] ?? rawSigners[0])['name']}' : (isCancelled ? 'ยกเลิกคำขอ' : null),
              'isDone': (!isCancelled && currentStage > 0) || isApproved || (hasSigner0 && !isCancelled),
              'isActive': !isCancelled && currentStage == 0 && !isApproved,
            },
            {
              'title': '3. ประธานสาขา / ผู้ช่วยคณบดี',
              'desc': 'พิจารณากลั่นกรองขั้นต้น',
              'signer': hasSigner1 ? 'ลงนามแล้วโดย: ${(rawSigners['1'] ?? rawSigners[1])['name']}' : null,
              'isDone': (!isCancelled && currentStage > 1) || isApproved || hasSigner1,
              'isActive': !isCancelled && currentStage == 1 && !isApproved,
            },
            {
              'title': '4. รองคณบดี',
              'desc': 'พิจารณากลั่นกรองตามสายงาน',
              'signer': hasSigner2 ? 'ลงนามแล้วโดย: ${(rawSigners['2'] ?? rawSigners[2])['name']}' : null,
              'isDone': (!isCancelled && currentStage > 2) || isApproved || hasSigner2,
              'isActive': !isCancelled && currentStage == 2 && !isApproved,
            },
            {
              'title': '5. คณบดีอนุมัติ',
              'desc': 'พิจารณาอนุมัติขั้นสุดท้าย',
              'signer': hasSigner3 ? 'อนุมัติแล้วโดย: ${(rawSigners['3'] ?? rawSigners[3])['name']}' : (isCancelled ? 'คำขอนี้ถูกยกเลิกแล้ว' : null),
              'isDone': isApproved || (!isCancelled && currentStage == 4),
              'isActive': !isCancelled && currentStage == 3 && !isApproved,
            },
          ];

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.alt_route_rounded, color: Color(0xFF1B5E20)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'ลำดับขั้นตอนคำขอ: ${item['category'] ?? ''}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ช่วงเวลา: ${item['start'] ?? item['start_date']} ถึง ${item['end'] ?? item['end_date']} (${item['days']} วัน)', style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
                const SizedBox(height: 14),
                for (int i = 0; i < steps.length; i++) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          CircleAvatar(
                            radius: 13,
                            backgroundColor: (steps[i]['isDone'] as bool)
                                ? const Color(0xFF1B5E20)
                                : ((steps[i]['isActive'] as bool) ? Colors.amber.shade700 : Colors.grey.shade300),
                            child: Icon(
                              (steps[i]['isDone'] as bool)
                                  ? Icons.check
                                  : ((steps[i]['isActive'] as bool) ? Icons.hourglass_top_rounded : Icons.circle),
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                          if (i < steps.length - 1)
                            Container(
                              width: 2,
                              height: 38,
                              color: (steps[i]['isDone'] as bool) ? const Color(0xFF1B5E20) : Colors.grey.shade300,
                            ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              steps[i]['title'] as String,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                                color: (steps[i]['isDone'] as bool)
                                    ? const Color(0xFF0F172A)
                                    : ((steps[i]['isActive'] as bool) ? Colors.amber.shade900 : Colors.grey),
                              ),
                            ),
                            Text(steps[i]['desc'] as String, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                            if (steps[i]['signer'] != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(steps[i]['signer'] as String, style: const TextStyle(fontSize: 11.5, color: Color(0xFF1B5E20), fontWeight: FontWeight.bold)),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด')),
        ],
      ),
    );
  }

  bool _hasAnyApproverSigned(Map<String, dynamic> item) {
    final int stage = int.tryParse((item['currentStage'] ?? item['current_stage'] ?? 0).toString()) ?? 0;
    if (stage > 0) return true;
    final rawSigners = (item['signers'] as Map<dynamic, dynamic>?) ?? {};
    for (final k in ['0', '1', '2', '3', 0, 1, 2, 3]) {
      if (rawSigners.containsKey(k)) return true;
    }
    return false;
  }

  Future<void> _cancelRequest(Map<String, dynamic> item) async {
    final int currentStage = int.tryParse((item['currentStage'] ?? item['current_stage'] ?? 0).toString()) ?? 0;
    final String status = (item['status'] ?? '').toString();

    if (status == 'อนุมัติเรียบร้อย' || currentStage >= 4 || _hasAnyApproverSigned(item)) {
      showAppSnackBar(
        context,
        message: 'ไม่สามารถยกเลิกได้: เนื่องจากมีผู้พิจารณาอนุมัติคำขอนี้ไปแล้วอย่างน้อย 1 ลำดับขั้น',
        isError: true,
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('ยืนยันยกเลิกคำขอ'),
        content: Text('คุณต้องการยกเลิกคำขอ "${item['category']}" (${item['start'] ?? item['start_date']} - ${item['end'] ?? item['end_date']}) ใช่หรือไม่?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ไม่ยกเลิก', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ยืนยันยกเลิก'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await supabase.from('leave_requests').update({'status': 'ยกเลิกแล้ว'}).eq('id', item['id']);

      item['status'] = 'ยกเลิกแล้ว';
      for (var req in globalLeaveRequests) {
        if (req['id'] == item['id']) req['status'] = 'ยกเลิกแล้ว';
      }

      await SupabaseDataService.fetchAllLeaveRequests();
      widget.onRefresh();
      if (mounted) {
        setState(() {});
        showAppSnackBar(context, message: 'ยกเลิกคำขอเรียบร้อยแล้ว');
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการยกเลิก: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sortedHistory = List<Map<String, dynamic>>.from(widget.history);
    sortedHistory.sort((a, b) {
      final aTime = DateTime.tryParse(a['created_at']?.toString() ?? '')?.millisecondsSinceEpoch 
          ?? int.tryParse(a['id']?.toString() ?? '') ?? 0;
      final bTime = DateTime.tryParse(b['created_at']?.toString() ?? '')?.millisecondsSinceEpoch 
          ?? int.tryParse(b['id']?.toString() ?? '') ?? 0;
      return bTime.compareTo(aTime);
    });

    final filteredHistory = sortedHistory.where((item) {
      if (filterStartDate == null && filterEndDate == null) return true;
      final itemStart = parseThaiDate(item['start'] ?? item['start_date']);
      if (itemStart == null) return true;

      if (filterStartDate != null && itemStart.isBefore(filterStartDate!)) {
        return false;
      }
      if (filterEndDate != null && itemStart.isAfter(filterEndDate!)) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: buildCustomFormAppBar(
        context: context,
        title: 'ประวัติการลาและติดตามสถานะคำร้อง',
        subtitle: 'ตรวจสอบสถานะคำร้องย้อนหลัง • เอกสาร PDF อิเล็กทรอนิกส์',
        icon: Icons.history_edu_rounded,
        gradientColors: const [Color(0xFF1E293B), Color(0xFF334155)],
        badgeText: 'ประวัติคำขอ',
      ),
      body: Column(
        children: [
          Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 860),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.shade300),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      const Icon(Icons.filter_alt_outlined, color: Color(0xFF1E293B)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_today, size: 15),
                          label: Text(
                            filterStartDate == null ? 'ตั้งแต่วันที่' : formatThaiDate(filterStartDate),
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: filterStartDate ?? DateTime.now(),
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null) setState(() => filterStartDate = picked);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.event, size: 15),
                          label: Text(
                            filterEndDate == null ? 'ถึงวันที่' : formatThaiDate(filterEndDate),
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: filterEndDate ?? DateTime.now(),
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null) setState(() => filterEndDate = picked);
                          },
                        ),
                      ),
                      if (filterStartDate != null || filterEndDate != null) ...[
                        const SizedBox(width: 6),
                        IconButton(
                          icon: const Icon(Icons.clear, color: Colors.red, size: 20),
                          tooltip: 'ล้างการกรอง',
                          onPressed: () => setState(() {
                            filterStartDate = null;
                            filterEndDate = null;
                          }),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          Expanded(
            child: filteredHistory.isEmpty
                ? const Center(child: Text('ไม่พบประวัติการยื่นคำร้องในช่วงเวลาที่เลือก', style: TextStyle(color: Colors.grey, fontSize: 14)))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: filteredHistory.length,
                    itemBuilder: (context, index) {
                      final item = filteredHistory[index];
                      final int stage = int.tryParse((item['currentStage'] ?? item['current_stage'] ?? 0).toString()) ?? 0;
                      final bool isTrip = item['isTrip'] == true || item['is_trip'] == true;
                      final String status = (item['status'] ?? 'กำลังดำเนินการ').toString();
                      final bool isCancelled = status == 'ยกเลิกแล้ว';
                      final bool isApproved = status == 'อนุมัติเรียบร้อย';
                      final bool isRejected = status == 'ไม่อนุมัติ';

                      final bool hasSigned = _hasAnyApproverSigned(item);
                      final bool canCancel = !isCancelled && !isApproved && !isRejected && stage == 0 && !hasSigned;

                      Color badgeBg = Colors.orange.shade50;
                      Color badgeBorder = Colors.orange.shade300;
                      Color badgeText = Colors.orange.shade900;

                      if (status == 'อนุมัติเรียบร้อย') {
                        badgeBg = Colors.green.shade50;
                        badgeBorder = Colors.green.shade300;
                        badgeText = Colors.green.shade900;
                      } else if (status == 'ไม่อนุมัติ') {
                        badgeBg = Colors.red.shade50;
                        badgeBorder = Colors.red.shade300;
                        badgeText = Colors.red.shade900;
                      } else if (isCancelled) {
                        badgeBg = Colors.grey.shade100;
                        badgeBorder = Colors.grey.shade300;
                        badgeText = Colors.grey.shade700;
                      }

                      final submitTimeText = formatSubmissionDateTime(item['created_at'], item['id']);
                      final start = (item['start'] ?? item['start_date'] ?? '').toString();
                      final end = (item['end'] ?? item['end_date'] ?? '').toString();
                      final days = (item['days'] ?? '').toString();
                      final category = (item['category'] ?? '').toString();

                      final rawSigners = (item['signers'] as Map<dynamic, dynamic>?) ?? {};
                      final attachUrl = (rawSigners['attachment']?['url'] ?? item['attachmentUrl'] ?? (!isTrip ? item['route_map_url'] : '') ?? '').toString().trim();

                      return Center(
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey.shade200)),
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              category,
                                              style: TextStyle(
                                                fontSize: 15, 
                                                fontWeight: FontWeight.bold, 
                                                color: isCancelled ? Colors.grey.shade600 : const Color(0xFF0F172A),
                                                decoration: isCancelled ? TextDecoration.lineThrough : null,
                                              ),
                                            ),
                                            if (submitTimeText.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(submitTimeText, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                                            ],
                                            const SizedBox(height: 3),
                                            Text('ช่วงเวลา: $start ถึง $end (จำนวน $days วัน)', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(8), border: Border.all(color: badgeBorder)),
                                        child: Text(status, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: badgeText)),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 18),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      if (attachUrl.isNotEmpty)
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: isTrip ? Colors.indigo.shade800 : Colors.deepOrange.shade800,
                                            side: BorderSide(color: isTrip ? Colors.indigo.shade300 : Colors.deepOrange.shade300),
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          ),
                                          icon: const Icon(Icons.attach_file_rounded, size: 15),
                                          label: Text(isTrip ? 'ดูหนังสือเชิญ/โครงการ' : 'ดูหลักฐานแนบ', style: const TextStyle(fontSize: 12)),
                                          onPressed: () async {
                                            await launchUrl(Uri.parse(attachUrl), mode: LaunchMode.externalApplication);
                                          },
                                        ),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: const Color(0xFF1B5E20),
                                          side: const BorderSide(color: Color(0xFF1B5E20)),
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        ),
                                        icon: const Icon(Icons.alt_route, size: 15),
                                        label: const Text('ขั้นตอนเอกสาร', style: TextStyle(fontSize: 12)),
                                        onPressed: () => _showTrackingDialog(item),
                                      ),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.blue.shade800,
                                          side: BorderSide(color: Colors.blue.shade300),
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        ),
                                        icon: const Icon(Icons.description_outlined, size: 15),
                                        label: const Text('ส่งออก Word', style: TextStyle(fontSize: 12)),
                                        onPressed: () => exportRequestToWord(context, item),
                                      ),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.indigo.shade800,
                                          side: BorderSide(color: Colors.indigo.shade300),
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        ),
                                        icon: const Icon(Icons.picture_as_pdf, size: 15),
                                        label: const Text('ดูเอกสาร PDF', style: TextStyle(fontSize: 12)),
                                        onPressed: () {
                                          final Map<int, Map<String, String>> safeSigners = {};
                                          if (item['signers'] != null) {
                                            (item['signers'] as Map).forEach((k, v) {
                                              final intKey = k is int ? k : (int.tryParse(k.toString()) ?? 0);
                                              safeSigners[intKey] = Map<String, String>.from(v as Map);
                                            });
                                          }

                                          final bool isWithExp = !category.contains('ไม่เบิก') &&
                                              (category.contains('เบิกค่าใช้จ่าย') || 
                                               item['isExpenseClaim'] == true || 
                                               item['is_expense_claim'] == true);
                                                                 
                                          final tripData = _prepareTripData(item);

                                          Navigator.push(
                                            context,
                                            createModernRoute(
                                              PdfViewScreen(
                                                title: 'เอกสาร $category',
                                                builder: (format) {
                                                  if (isTrip) {
                                                    if (isWithExp) {
                                                      return buildTripWithExpensePdf(
                                                        format: format,
                                                        profile: widget.profile,
                                                        category: category,
                                                        reason: item['reason'] ?? '',
                                                        start: start,
                                                        end: end,
                                                        stats: widget.stats,
                                                        signers: safeSigners,
                                                        tripData: tripData,
                                                        attachmentUrl: attachUrl,
                                                      );
                                                    } else {
                                                      return buildTripWithoutExpensePdf(
                                                        format: format,
                                                        profile: widget.profile,
                                                        category: category,
                                                        reason: item['reason'] ?? '',
                                                        start: start,
                                                        end: end,
                                                        stats: widget.stats,
                                                        signers: safeSigners,
                                                        tripData: tripData,
                                                        attachmentUrl: attachUrl,
                                                      );
                                                    }
                                                  } else {
                                                    return buildSafePdf(
                                                      format: format,
                                                      profile: widget.profile,
                                                      isVacation: reqIsVacation(item),
                                                      category: category,
                                                      reason: (item['reason'] ?? '').toString().isNotEmpty ? item['reason'] : '-',
                                                      start: start.isNotEmpty ? start : '-',
                                                      end: end.isNotEmpty ? end : '-',
                                                      days: days.isNotEmpty ? days : '-',
                                                      lastStart: '-',
                                                      lastEnd: '-',
                                                      lastDays: '-',
                                                      contact: (item['contact'] ?? '').toString().isNotEmpty ? item['contact'] : '-',
                                                      delegate: (item['delegate'] ?? '').toString().isNotEmpty ? item['delegate'] : '-',
                                                      stats: widget.stats,
                                                      signers: safeSigners,
                                                      attachmentUrl: attachUrl,
                                                    );
                                                  }
                                                },
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                      if (canCancel)
                                        TextButton.icon(
                                          style: TextButton.styleFrom(foregroundColor: Colors.red),
                                          icon: const Icon(Icons.cancel_outlined, size: 15),
                                          label: const Text('ยกเลิกคำขอ', style: TextStyle(fontSize: 12)),
                                          onPressed: () => _cancelRequest(item),
                                        )
                                      else if (isCancelled)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                          child: Text('คำขอนี้ยกเลิกแล้ว', style: TextStyle(fontSize: 12, color: Colors.grey.shade500, fontStyle: FontStyle.italic)),
                                        )
                                      else if (!isApproved && !isRejected && hasSigned)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                          child: Text('อยู่ระหว่างพิจารณาตามสายงาน (ล็อกการยกเลิก)', style: TextStyle(fontSize: 11.5, color: Colors.teal.shade700, fontWeight: FontWeight.w600)),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  bool reqIsVacation(Map<String, dynamic> item) => item['isVacation'] == true || item['is_vacation'] == true;
  bool reqIsTrip(Map<String, dynamic> item) => item['isTrip'] == true || item['is_trip'] == true;
}


// ====================================================
// วิดเจ็ตแสดงตัวอย่างเอกสาร A4 ด้านขวาแบบ Real-time (Split-Screen Live Preview)
// ====================================================
Widget buildResponsiveSplitForm({
  required Widget formChild,
  required Widget previewChild,
}) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final isWide = constraints.maxWidth >= 1020;
      if (!isWide) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  formChild,
                  const SizedBox(height: 18),
                  const Row(
                    children: [
                      Icon(Icons.description_outlined, color: Color(0xFF1B5E20), size: 20),
                      SizedBox(width: 8),
                      Text(
                        'ตัวอย่างเอกสารจริง (อัปเดตอัตโนมัติตามข้อมูลที่กรอก)',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  previewChild,
                  const SizedBox(height: 28),
                ],
              ),
            ),
          ),
        );
      }

      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 11,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: formChild,
            ),
          ),
          Container(width: 1, color: Colors.grey.shade300),
          Expanded(
            flex: 10,
            child: Container(
              height: double.infinity,
              color: const Color(0xFFE2E8F0),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.visibility_rounded, color: Colors.tealAccent, size: 18),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'ตัวอย่างเอกสารราชการ (อัปเดตสดตามที่กำลังพิมพ์)',
                              style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.tealAccent.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'LIVE A4',
                              style: TextStyle(color: Colors.tealAccent, fontSize: 10.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    previewChild,
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}


Widget _buildLiveExpenseLine({
  required String label,
  required String amount,
  bool isBold = false,
}) {
  final style = TextStyle(
    fontSize: isBold ? 11.5 : 11,
    fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
    color: isBold ? const Color(0xFF15803D) : Colors.black87,
  );
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 1),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: style)),
        SizedBox(width: 44, child: Text('เป็นเงิน', style: style, textAlign: TextAlign.right)),
        SizedBox(width: 64, child: Text(amount, style: style, textAlign: TextAlign.right)),
        SizedBox(width: 28, child: Text('บาท', style: style, textAlign: TextAlign.right)),
      ],
    ),
  );
}

Widget _buildA4PaperContainer({required Widget child, String? pageBadge}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 26),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: Colors.grey.shade300),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.08),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pageBadge != null) ...[
          Align(
            alignment: Alignment.topRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Text(pageBadge, style: TextStyle(fontSize: 10, color: Colors.grey.shade700, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 6),
        ],
        child,
      ],
    ),
  );
}

Widget buildLiveLeavePaperPreview({
  required bool isVacation,
  required String category,
  required String fullName,
  required String position,
  required String faculty,
  required String reason,
  required String start,
  required String end,
  required int daysInt,
  required String contact,
  required String delegate,
  required Map<String, dynamic> stats,
  required String attachmentName,
  Uint8List? attachmentBytes,
  String? attachmentUrl,
}) {
  final today = DateTime.now();
  String vOrDash(String s) => s.trim().isNotEmpty ? ' ${s.trim()} ' : ' ...................... ';

  final int sickCount = stats['sick_count'] ?? 0;
  final int sickDays = stats['sick_days'] ?? 0;
  final int personalCount = stats['personal_count'] ?? 0;
  final int personalDays = stats['personal_days'] ?? 0;

  final ent = calculateVacationEntitlement(
    workStartDate: appUserData['workStartDate'] ?? appUserData['work_start_date'],
    workYears: int.tryParse((appUserData['workYears'] ?? appUserData['work_years'] ?? 0).toString()) ?? 0,
    workMonths: int.tryParse((appUserData['workMonths'] ?? appUserData['work_months'] ?? 0).toString()) ?? 0,
  );
  final int maxTotal = int.tryParse((stats['vacation_max_total'] ?? ent['maxTotal'] ?? 20).toString()) ?? 20;
  final int quota = int.tryParse((stats['vacation_quota'] ?? ent['quota'] ?? 10).toString()) ?? 10;
  final int rawAccum = int.tryParse((stats['vacation_accumulated'] ?? 0).toString()) ?? 0;
  final int accum = (rawAccum + quota > maxTotal) ? (maxTotal - quota).clamp(0, maxTotal) : rawAccum;
  final int used = int.tryParse((stats['vacation_used'] ?? 0).toString()) ?? 0;

  return _buildA4PaperContainer(
    pageBadge: isVacation ? 'แบบใบลาพักผ่อน (A4)' : 'แบบใบลาป่วย / ลากิจส่วนตัว (A4)',
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text(
              isVacation ? 'แบบใบลาพักผ่อน' : 'แบบใบลาป่วย ลากิจส่วนตัว',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.topRight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('เขียนที่  มหาวิทยาลัยราชภัฏชัยภูมิ', style: TextStyle(fontSize: 11.5)),
                Text('วันที่  ${today.day}  เดือน  ${thaiMonths[today.month]}  พ.ศ.  ${today.year + 543}', style: const TextStyle(fontSize: 11.5)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('เรื่อง   ขออนุญาต${isVacation ? "ลาพักผ่อน" : category}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
          const Text('เรียน   อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 8),
          if (!isVacation)
            RichText(
              text: TextSpan(
                style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.6),
                children: [
                  const TextSpan(text: '        ข้าพเจ้า '),
                  TextSpan(text: vOrDash(fullName), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B5E20))),
                  const TextSpan(text: ' ตำแหน่ง '),
                  TextSpan(text: vOrDash(position), style: const TextStyle(fontWeight: FontWeight.bold)),
                  const TextSpan(text: '\nสังกัด '),
                  TextSpan(text: vOrDash(faculty), style: const TextStyle(fontWeight: FontWeight.bold)),
                  const TextSpan(text: '\nขอลา   '),
                  TextSpan(
                    text: category == 'ลาป่วย' ? '( ✓ ) ป่วย เนื่องจาก ' : '(   ) ป่วย เนื่องจาก ',
                    style: TextStyle(fontWeight: category == 'ลาป่วย' ? FontWeight.bold : FontWeight.normal),
                  ),
                  TextSpan(
                    text: category == 'ลาป่วย' ? vOrDash(reason) : ' - ',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
                  ),
                  const TextSpan(text: '\n           '),
                  TextSpan(
                    text: category == 'ลากิจส่วนตัว' ? '( ✓ ) กิจส่วนตัว เนื่องจาก ' : '(   ) กิจส่วนตัว เนื่องจาก ',
                    style: TextStyle(fontWeight: category == 'ลากิจส่วนตัว' ? FontWeight.bold : FontWeight.normal),
                  ),
                  TextSpan(
                    text: category == 'ลากิจส่วนตัว' ? vOrDash(reason) : ' - ',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
                  ),
                  const TextSpan(text: '\nตั้งแต่วันที่ '),
                  TextSpan(text: vOrDash(start), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                  const TextSpan(text: ' ถึงวันที่ '),
                  TextSpan(text: vOrDash(end), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                  const TextSpan(text: ' มีกำหนด '),
                  TextSpan(text: daysInt > 0 ? ' $daysInt ' : ' - ', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                  const TextSpan(text: ' วัน\nในระหว่างลาจะติดต่อข้าพเจ้าได้ที่ '),
                  TextSpan(text: vOrDash(contact), style: const TextStyle(fontWeight: FontWeight.bold)),
                  const TextSpan(text: '\nซึ่งในระหว่างลานี้ ข้าพเจ้ามีภาระงานได้มอบหมายให้ '),
                  TextSpan(text: vOrDash(delegate), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                  const TextSpan(text: ' เป็นผู้ดูแลปฏิบัติ และรับผิดชอบงาน แทนข้าพเจ้า'),
                ],
              ),
            )
          else
            RichText(
              text: TextSpan(
                style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.6),
                children: [
                  const TextSpan(text: '        ข้าพเจ้า '),
                  TextSpan(text: vOrDash(fullName), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B5E20))),
                  const TextSpan(text: ' ตำแหน่ง '),
                  TextSpan(text: vOrDash(position), style: const TextStyle(fontWeight: FontWeight.bold)),
                  const TextSpan(text: '\nสังกัด '),
                  TextSpan(text: vOrDash(faculty), style: const TextStyle(fontWeight: FontWeight.bold)),
                  const TextSpan(text: '\nมีวันลาพักผ่อนสะสม '),
                  TextSpan(text: ' $accum ', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const TextSpan(text: ' วันทำการ  มีสิทธิลาพักผ่อนประจำปีนี้อีก '),
                  TextSpan(text: ' $quota ', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const TextSpan(text: ' วันทำการ  รวมเป็น '),
                  TextSpan(text: ' ${accum + quota} ', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const TextSpan(text: ' วันทำการ\nขอลาพักผ่อนตั้งแต่วันที่ '),
                  TextSpan(text: vOrDash(start), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                  const TextSpan(text: ' ถึงวันที่ '),
                  TextSpan(text: vOrDash(end), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                  const TextSpan(text: ' มีกำหนด '),
                  TextSpan(text: daysInt > 0 ? ' $daysInt ' : ' - ', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                  const TextSpan(text: ' วัน\nในระหว่างลาจะติดต่อข้าพเจ้าได้ที่ '),
                  TextSpan(text: vOrDash(contact), style: const TextStyle(fontWeight: FontWeight.bold)),
                  const TextSpan(text: '\nซึ่งในระหว่างลานี้ ข้าพเจ้ามีภาระงานได้มอบหมายให้ '),
                  TextSpan(text: vOrDash(delegate), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                  const TextSpan(text: ' เป็นผู้ดูแลปฏิบัติ และรับผิดชอบงาน แทนข้าพเจ้า'),
                ],
              ),
            ),
          const SizedBox(height: 8),
          const Text('        จึงเรียนมาเพื่อโปรดพิจารณาอนุญาต', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Column(
                children: [
                  const Text('(ลงชื่อ).....................................................', style: TextStyle(fontSize: 11)),
                  Text('(${fullName.isNotEmpty ? fullName : "-"})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  const Text('ผู้ขออนุญาต/มอบหมายงาน', style: TextStyle(fontSize: 10.5, color: Colors.black54)),
                ],
              ),
              Column(
                children: [
                  const Text('(ลงชื่อ).....................................................', style: TextStyle(fontSize: 11)),
                  Text('(${delegate.trim().isNotEmpty ? delegate : "-"})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  const Text('ผู้ดูแลรับผิดชอบ/รับมอบหมายงาน', style: TextStyle(fontSize: 10.5, color: Colors.black54)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('สถิติการลาในปีงบประมาณ พ.ศ. ${today.year + 543}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
          const SizedBox(height: 6),
          if (!isVacation)
            Table(
              border: TableBorder.all(color: Colors.black54, width: 0.7),
              children: [
                TableRow(
                  decoration: BoxDecoration(color: Colors.grey.shade100),
                  children: const [
                    Padding(padding: EdgeInsets.all(4), child: Text('ประเภท', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10))),
                    Padding(padding: EdgeInsets.all(4), child: Text('ลามาแล้ว\n(ครั้ง)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                    Padding(padding: EdgeInsets.all(4), child: Text('ลามาแล้ว\n(วัน)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                    Padding(padding: EdgeInsets.all(4), child: Text('ลาครั้งนี้\n(ครั้ง)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                    Padding(padding: EdgeInsets.all(4), child: Text('ลาครั้งนี้\n(วัน)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                    Padding(padding: EdgeInsets.all(4), child: Text('รวมเป็น\n(ครั้ง)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                    Padding(padding: EdgeInsets.all(4), child: Text('รวมเป็น\n(วัน)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                  ],
                ),
                TableRow(
                  children: [
                    const Padding(padding: EdgeInsets.all(4), child: Text('ลาป่วย', style: TextStyle(fontSize: 10.5))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(sickCount), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(sickDays), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(category == 'ลาป่วย' && daysInt > 0 ? '1' : '-', textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(category == 'ลาป่วย' ? formatPdfCell(daysInt) : '-', textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(sickCount + (category == 'ลาป่วย' && daysInt > 0 ? 1 : 0)), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(sickDays + (category == 'ลาป่วย' ? daysInt : 0)), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold))),
                  ],
                ),
                TableRow(
                  children: [
                    const Padding(padding: EdgeInsets.all(4), child: Text('ลากิจส่วนตัว', style: TextStyle(fontSize: 10.5))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(personalCount), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(personalDays), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(category == 'ลากิจส่วนตัว' && daysInt > 0 ? '1' : '-', textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(category == 'ลากิจส่วนตัว' ? formatPdfCell(daysInt) : '-', textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(personalCount + (category == 'ลากิจส่วนตัว' && daysInt > 0 ? 1 : 0)), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(personalDays + (category == 'ลากิจส่วนตัว' ? daysInt : 0)), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold))),
                  ],
                ),
              ],
            )
          else
            Table(
              border: TableBorder.all(color: Colors.black54, width: 0.7),
              children: [
                TableRow(
                  decoration: BoxDecoration(color: Colors.grey.shade100),
                  children: const [
                    Padding(padding: EdgeInsets.all(5), child: Text('ลามาแล้ว (วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10))),
                    Padding(padding: EdgeInsets.all(5), child: Text('ลาครั้งนี้ (วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10))),
                    Padding(padding: EdgeInsets.all(5), child: Text('รวมเป็น (วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10))),
                    Padding(padding: EdgeInsets.all(5), child: Text('คงเหลือวันลา (วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10))),
                  ],
                ),
                TableRow(
                  children: [
                    Padding(padding: const EdgeInsets.all(5), child: Text(formatPdfCell(used), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11))),
                    Padding(padding: const EdgeInsets.all(5), child: Text(formatPdfCell(daysInt), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.all(5), child: Text(formatPdfCell(used + daysInt), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.all(5), child: Text(formatPdfCell((accum + quota) - (used + daysInt)), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)))),
                  ],
                ),
              ],
            ),
          if (attachmentName.isNotEmpty || (attachmentUrl != null && attachmentUrl.isNotEmpty)) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.attach_file, size: 16, color: Colors.deepOrange),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'เอกสารแนบ (หน้าที่ 2): ${attachmentName.isNotEmpty ? attachmentName : "เอกสารหลักฐานแนบ"}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.deepOrange),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class SickOrPersonalLeavePage extends StatefulWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic> stats;
  final String initialCategory;
  final Map<String, dynamic>? editingRequest;
  final Function(Map<String, dynamic>) onSubmit;

  const SickOrPersonalLeavePage({
    super.key,
    required this.profile,
    required this.stats,
    this.initialCategory = 'ลาป่วย',
    this.editingRequest,
    required this.onSubmit,
  });

  @override
  State<SickOrPersonalLeavePage> createState() => _SickOrPersonalLeavePageState();
}

class _SickOrPersonalLeavePageState extends State<SickOrPersonalLeavePage> {
  late String leaveCategory;
  final reasonCtrl = TextEditingController();
  DateTime? startDate;
  DateTime? endDate;
  int calculatedDays = 0;

  late TextEditingController fullNameCtrl;
  late TextEditingController positionCtrl;
  late TextEditingController facultyCtrl;
  late TextEditingController phoneCtrl;
  late TextEditingController emailCtrl;
  final delegateCtrl = TextEditingController();

  String attachmentUrl = '';
  String attachmentName = '';
  Uint8List? attachmentBytes;
  bool isUploadingAttachment = false;

  @override
  void initState() {
    super.initState();
    final req = widget.editingRequest;
    if (req != null) {
      final cat = (req['category'] ?? widget.initialCategory).toString();
      leaveCategory = (cat == 'ลากิจส่วนตัว') ? 'ลากิจส่วนตัว' : 'ลาป่วย';
      fullNameCtrl = TextEditingController(text: (req['fullName'] ?? req['full_name'] ?? '').toString());
      positionCtrl = TextEditingController(text: getHighestPosition(req['position'] ?? 'อาจารย์'));
      facultyCtrl = TextEditingController(text: (req['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์').toString());
      reasonCtrl.text = (req['reason'] ?? '').toString() == '-' ? '' : (req['reason'] ?? '').toString();
      startDate = parseThaiDate(req['start'] ?? req['start_date']);
      endDate = parseThaiDate(req['end'] ?? req['end_date']);
      calculatedDays = int.tryParse((req['days'] ?? '0').toString()) ?? calculateDays(startDate, endDate);
      delegateCtrl.text = (req['delegate'] ?? '').toString() == '-' ? '' : (req['delegate'] ?? '').toString();

      final rawContact = (req['contact'] ?? '').toString();
      String parsedPhone = (widget.profile['phone'] ?? '').toString();
      String parsedEmail = (widget.profile['email'] ?? '').toString();
      if (rawContact.isNotEmpty && rawContact != '-') {
        for (final part in rawContact.split('|')) {
          final p = part.trim();
          if (p.startsWith('โทร.')) {
            parsedPhone = p.replaceFirst('โทร.', '').trim();
          } else if (p.startsWith('อีเมล:')) {
            parsedEmail = p.replaceFirst('อีเมล:', '').trim();
          } else if (RegExp(r'^[0-9]+$').hasMatch(p)) {
            parsedPhone = p;
          }
        }
      }
      phoneCtrl = TextEditingController(text: parsedPhone);
      emailCtrl = TextEditingController(text: parsedEmail);

      final rawSigners = (req['signers'] as Map<dynamic, dynamic>?) ?? {};
      attachmentUrl = (req['attachmentUrl'] ?? req['attachment_url'] ?? rawSigners['attachment']?['url'] ?? req['route_map_url'] ?? '').toString().trim();
      attachmentName = (req['attachmentName'] ?? req['attachment_name'] ?? rawSigners['attachment']?['name'] ?? '').toString().trim();
      if (attachmentUrl.isNotEmpty && attachmentName.isEmpty) {
        attachmentName = 'เอกสารหลักฐานแนบเดิม';
      }
    } else {
      leaveCategory = (widget.initialCategory == 'ลากิจส่วนตัว') ? 'ลากิจส่วนตัว' : 'ลาป่วย';
      final name = '${widget.profile['title'] ?? ''} ${widget.profile['firstName'] ?? ''} ${widget.profile['lastName'] ?? ''}'.trim();
      fullNameCtrl = TextEditingController(text: name);
      positionCtrl = TextEditingController(text: getHighestPosition(widget.profile['position'] ?? 'อาจารย์', widget.profile['positions']));
      facultyCtrl = TextEditingController(text: widget.profile['faculty'] ?? '');
      phoneCtrl = TextEditingController(text: (widget.profile['phone'] ?? '').toString());
      emailCtrl = TextEditingController(text: (widget.profile['email'] ?? '').toString());
    }

    reasonCtrl.addListener(() { if (mounted) setState(() {}); });
    phoneCtrl.addListener(() { if (mounted) setState(() {}); });
    emailCtrl.addListener(() { if (mounted) setState(() {}); });
  }

  Future<void> _pickAndUploadAttachment() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
      );
      if (result != null && result.files.single.bytes != null) {
        final file = result.files.single;
        final bytes = file.bytes!;
        final originalName = file.name;
        final ext = file.extension ?? 'pdf';
        final empId = widget.profile['employeeId'] ?? 'user';
        final safePath = '${empId}_evidence_${DateTime.now().millisecondsSinceEpoch}.$ext';

        setState(() {
          isUploadingAttachment = true;
          attachmentBytes = bytes;
          attachmentName = originalName;
        });

        final uploadedUrl = await SupabaseDataService.uploadStorageFile(
          bucket: 'contracts',
          path: safePath,
          bytes: bytes,
        );

        setState(() {
          isUploadingAttachment = false;
          if (uploadedUrl != null) {
            attachmentUrl = uploadedUrl;
          }
        });

        if (mounted) {
          showAppSnackBar(context, message: 'แนบไฟล์หลักฐานสำเร็จ');
        }
      }
    } catch (e) {
      setState(() => isUploadingAttachment = false);
      if (mounted) {
        showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการอัปโหลด: $e', isError: true);
      }
    }
  }

  Widget _buildSickPersonalTable() {
    final int sickCount = widget.stats['sick_count'] ?? 0;
    final int sickDays = widget.stats['sick_days'] ?? 0;
    final int personalCount = widget.stats['personal_count'] ?? 0;
    final int personalDays = widget.stats['personal_days'] ?? 0;

    final isSick = leaveCategory == 'ลาป่วย';
    final isPersonal = leaveCategory == 'ลากิจส่วนตัว';

    final int sickThisTimeCount = (isSick && calculatedDays > 0) ? 1 : 0;
    final int sickThisTimeDays = isSick ? calculatedDays : 0;
    final int sickTotalCount = sickCount + sickThisTimeCount;
    final int sickTotalDays = sickDays + sickThisTimeDays;

    final int personalThisTimeCount = (isPersonal && calculatedDays > 0) ? 1 : 0;
    final int personalThisTimeDays = isPersonal ? calculatedDays : 0;
    final int personalTotalCount = personalCount + personalThisTimeCount;
    final int personalTotalDays = personalDays + personalThisTimeDays;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'สถิติการลาในปีงบประมาณ พ.ศ. ${DateTime.now().year + 543}',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
        ),
        const SizedBox(height: 8),
        Table(
          border: TableBorder.all(color: Colors.grey.shade400, width: 1),
          columnWidths: const {
            0: const FlexColumnWidth(1.8),
            1: const FlexColumnWidth(1.1),
            2: const FlexColumnWidth(1.2),
            3: const FlexColumnWidth(1.1),
            4: const FlexColumnWidth(1.2),
            5: const FlexColumnWidth(1.1),
            6: const FlexColumnWidth(1.2),
          },
          children: [
            TableRow(
              decoration: BoxDecoration(color: Colors.grey.shade100),
              children: const [
                Padding(padding: EdgeInsets.symmetric(vertical: 6, horizontal: 2), child: Text('ประเภท', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Padding(padding: EdgeInsets.symmetric(vertical: 6, horizontal: 2), child: Text('ลามาแล้ว\n(ครั้ง)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5))),
                Padding(padding: EdgeInsets.symmetric(vertical: 6, horizontal: 2), child: Text('ลามาแล้ว\n(วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5))),
                Padding(padding: EdgeInsets.symmetric(vertical: 6, horizontal: 2), child: Text('ลาครั้งนี้\n(ครั้ง)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5))),
                Padding(padding: EdgeInsets.symmetric(vertical: 6, horizontal: 2), child: Text('ลาครั้งนี้\n(วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5))),
                Padding(padding: EdgeInsets.symmetric(vertical: 6, horizontal: 2), child: Text('รวมเป็น\n(ครั้ง)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5))),
                Padding(padding: EdgeInsets.symmetric(vertical: 6, horizontal: 2), child: Text('รวมเป็น\n(วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5))),
              ],
            ),
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Text('ลาป่วย', style: TextStyle(fontSize: 11.5, fontWeight: isSick ? FontWeight.bold : FontWeight.w600, color: isSick ? Colors.orange.shade900 : Colors.black87)),
                ),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatCellNumber(sickCount), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5))),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatCellNumber(sickDays), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5))),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                  child: Text(
                    formatCellNumber(sickThisTimeCount),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, fontWeight: isSick ? FontWeight.bold : FontWeight.normal, color: isSick ? Colors.orange.shade900 : Colors.black87),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                  child: Text(
                    formatCellNumber(sickThisTimeDays),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, fontWeight: isSick ? FontWeight.bold : FontWeight.normal, color: isSick ? Colors.orange.shade900 : Colors.black87),
                  ),
                ),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatCellNumber(sickTotalCount), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold))),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatCellNumber(sickTotalDays), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold))),
              ],
            ),
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Text('ลากิจส่วนตัว', style: TextStyle(fontSize: 11.5, fontWeight: isPersonal ? FontWeight.bold : FontWeight.w600, color: isPersonal ? Colors.blue.shade900 : Colors.black87)),
                ),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatCellNumber(personalCount), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5))),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatCellNumber(personalDays), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5))),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                  child: Text(
                    formatCellNumber(personalThisTimeCount),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, fontWeight: isPersonal ? FontWeight.bold : FontWeight.normal, color: isPersonal ? Colors.blue.shade900 : Colors.black87),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                  child: Text(
                    formatCellNumber(personalThisTimeDays),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, fontWeight: isPersonal ? FontWeight.bold : FontWeight.normal, color: isPersonal ? Colors.blue.shade900 : Colors.black87),
                  ),
                ),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatCellNumber(personalTotalCount), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold))),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatCellNumber(personalTotalDays), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold))),
              ],
            ),
          ],
        ),
      ],
    );
  }

  void _confirmAndSubmit() {
    if (fullNameCtrl.text.trim().isEmpty) {
      showAppSnackBar(context, message: 'ไม่พบข้อมูลผู้ขอในระบบ กรุณาตรวจสอบโปรไฟล์', isError: true);
      return;
    }
    if (reasonCtrl.text.trim().isEmpty) {
      showAppSnackBar(context, message: 'กรุณาระบุเหตุผลการลา ($leaveCategory)', isWarning: true);
      return;
    }
    if (startDate == null || endDate == null || calculatedDays <= 0) {
      showAppSnackBar(context, message: 'กรุณาเลือกช่วงเวลาการลาที่ถูกต้อง', isWarning: true);
      return;
    }
    if (phoneCtrl.text.trim().isEmpty) {
      showAppSnackBar(context, message: 'กรุณาระบุเบอร์โทรศัพท์ที่ติดต่อได้ระหว่างลา', isWarning: true);
      return;
    }
    if (delegateCtrl.text.trim().isEmpty) {
      showAppSnackBar(context, message: 'กรุณาเลือกผู้ปฏิบัติงานแทน (อาจารย์)', isWarning: true);
      return;
    }

    final contactStr = [
      if (phoneCtrl.text.trim().isNotEmpty) 'โทร. ${phoneCtrl.text.trim()}',
      if (emailCtrl.text.trim().isNotEmpty) 'อีเมล: ${emailCtrl.text.trim()}',
    ].join(' | ');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.help_outline, color: Color(0xFF1B5E20)),
            const SizedBox(width: 8),
            Text('ยืนยันการยื่นแบบใบ$leaveCategory', style: const TextStyle(fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ประเภท: $leaveCategory', style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('เหตุผล: ${reasonCtrl.text}'),
            Text('ระยะเวลา: ${formatThaiDate(startDate)} ถึง ${formatThaiDate(endDate)} ($calculatedDays วัน)'),
            Text('ผู้ปฏิบัติหน้าที่แทน: ${delegateCtrl.text}'),
            if (attachmentName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('หลักฐานแนบ: $attachmentName', style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.bold)),
            ],
            const Divider(height: 20),
            const Text('เมื่อส่งแล้ว คำร้องจะถูกส่งไปยัง "เจ้าหน้าที่บริหารงานทั่วไป" เพื่อตรวจสอบ', style: TextStyle(fontSize: 12.5, color: Colors.blueGrey)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white, elevation: 0),
            onPressed: () {
              Navigator.pop(ctx);
              widget.onSubmit({
                'id': widget.editingRequest != null ? widget.editingRequest!['id'] : DateTime.now().millisecondsSinceEpoch.toString(),
                'fullName': fullNameCtrl.text,
                'faculty': facultyCtrl.text,
                'position': positionCtrl.text,
                'isVacation': false,
                'isTrip': false,
                'category': leaveCategory,
                'reason': reasonCtrl.text.trim().isNotEmpty ? reasonCtrl.text.trim() : '-',
                'start': formatThaiDate(startDate),
                'end': formatThaiDate(endDate),
                'days': '$calculatedDays',
                'contact': contactStr.isNotEmpty ? contactStr : '-',
                'delegate': delegateCtrl.text.isNotEmpty ? delegateCtrl.text : '-',
                'lastStart': '-',
                'lastEnd': '-',
                'lastDays': '-',
                'currentStage': 0,
                'status': 'กำลังดำเนินการ',
                'signers': <String, dynamic>{},
                'attachmentUrl': attachmentUrl,
                'attachmentName': attachmentName,
              });
              Navigator.pop(context);
              showAppSnackBar(context, message: 'ส่งคำขออนุมัติการลา ($leaveCategory) เรียบร้อยแล้ว');
            },
            child: const Text('ยืนยันส่งคำขอ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: buildCustomFormAppBar(
        context: context,
        title: 'แบบใบลาป่วย ลากิจส่วนตัว',
        subtitle: 'ระบบสารสนเทศบุคลากรระดับคณะ • มหาวิทยาลัยราชภัฏชัยภูมิ',
        icon: Icons.sick_outlined,
        gradientColors: const [Color(0xFFD97706), Color(0xFFF59E0B)],
        badgeText: 'ลาป่วย / ลากิจ',
      ),
      body: buildResponsiveSplitForm(
        formChild: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
                SizedBox(
                  width: double.infinity,
                  child: Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey.shade200)),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('แบบใบลาป่วย ลากิจส่วนตัว', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(8)),
                                child: Text('วันที่: ${today.day} ${thaiMonths[today.month]} ${today.year + 543}', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange.shade900, fontSize: 12)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text('เขียนที่: มหาวิทยาลัยราชภัฏชัยภูมิ', style: TextStyle(color: Colors.grey, fontSize: 12.5)),
                          const Text('เรียน: อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ', style: TextStyle(color: Colors.grey, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                buildLeaveSectionCard(
                  title: '1. ข้อมูลผู้ขออนุญาตลา',
                  icon: Icons.person_outline_rounded,
                  color: Colors.blueGrey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: fullNameCtrl,
                        readOnly: true,
                        decoration: const InputDecoration(labelText: 'ข้าพเจ้า (ชื่อ-นามสกุล)', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F5F9), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(child: TextFormField(controller: positionCtrl, readOnly: true, decoration: const InputDecoration(labelText: 'ตำแหน่ง', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F5F9), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)))),
                          const SizedBox(width: 12),
                          Expanded(child: TextFormField(controller: facultyCtrl, readOnly: true, decoration: const InputDecoration(labelText: 'สังกัด', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F5F9), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)))),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                buildLeaveSectionCard(
                  title: '2. รายละเอียดคำขอลา',
                  icon: Icons.assignment_outlined,
                  color: Colors.orange.shade800,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        value: leaveCategory,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'ขอลาประเภท * (เลือกลาป่วย หรือ ลากิจส่วนตัว)',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                        items: const ['ลาป่วย', 'ลากิจส่วนตัว']
                            .map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontWeight: FontWeight.bold))))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              leaveCategory = val;
                              reasonCtrl.clear();
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 12),

                      TextField(
                        controller: reasonCtrl,
                        decoration: InputDecoration(
                          labelText: leaveCategory == 'ลาป่วย' ? 'เนื่องจาก (ระบุอาการป่วย) *' : 'เนื่องจาก (ระบุเหตุผลการลากิจ) *',
                          hintText: leaveCategory == 'ลาป่วย' ? 'เช่น มีไข้สูง ปวดศีรษะ หรือพบแพทย์' : 'เช่น มีธุระติดต่อราชการ หรือกิจธุระจำเป็น',
                          border: const OutlineInputBorder(),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 14),

                      const Text('ช่วงเวลาที่ขอลา *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 8),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 500;
                          final startBtn = OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                            icon: const Icon(Icons.calendar_today, size: 16),
                            label: Text(startDate == null ? 'ตั้งแต่วันที่ *' : formatThaiDate(startDate), overflow: TextOverflow.ellipsis),
                            onPressed: () async {
                              final picked = await showDatePicker(context: context, initialDate: startDate ?? DateTime.now(), firstDate: DateTime(2025), lastDate: DateTime(2035));
                              if (picked != null) {
                                setState(() {
                                  startDate = picked;
                                  calculatedDays = calculateDays(startDate, endDate);
                                });
                              }
                            },
                          );

                          final endBtn = OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                            icon: const Icon(Icons.event, size: 16),
                            label: Text(endDate == null ? 'ถึงวันที่ *' : formatThaiDate(endDate), overflow: TextOverflow.ellipsis),
                            onPressed: () async {
                              final picked = await showDatePicker(context: context, initialDate: endDate ?? (startDate ?? DateTime.now()), firstDate: startDate ?? DateTime(2025), lastDate: DateTime(2035));
                              if (picked != null) {
                                setState(() {
                                  endDate = picked;
                                  calculatedDays = calculateDays(startDate, endDate);
                                });
                              }
                            },
                          );

                          final badgeBox = Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(color: Colors.orange.shade50, border: Border.all(color: Colors.orange.shade300), borderRadius: BorderRadius.circular(8)),
                            alignment: Alignment.center,
                            child: Text(calculatedDays > 0 ? 'มีกำหนด: $calculatedDays วัน' : 'ยังไม่เลือกวัน', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange.shade900, fontSize: 13)),
                          );

                          if (isNarrow) {
                            return Column(children: [Row(children: [Expanded(child: startBtn), const SizedBox(width: 8), Expanded(child: endBtn)]), const SizedBox(height: 8), SizedBox(width: double.infinity, child: badgeBox)]);
                          }
                          return Row(children: [Expanded(flex: 3, child: startBtn), const SizedBox(width: 8), Expanded(flex: 3, child: endBtn), const SizedBox(width: 8), Expanded(flex: 2, child: badgeBox)]);
                        },
                      ),
                      const SizedBox(height: 16),
                      const Divider(height: 1),
                      const SizedBox(height: 14),

                      _buildSickPersonalTable(),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                buildLeaveSectionCard(
                  title: '3. ช่องทางติดต่อและมอบหมายภาระงาน',
                  icon: Icons.contact_phone_outlined,
                  color: Colors.teal,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: phoneCtrl,
                              maxLength: 10,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(labelText: 'เบอร์โทรศัพท์ที่ติดต่อได้ *', border: OutlineInputBorder(), counterText: '', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(labelText: 'อีเมลติดต่อ', border: OutlineInputBorder(), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              readOnly: true,
                              controller: delegateCtrl,
                              decoration: const InputDecoration(labelText: 'ผู้ดูแลปฏิบัติงานแทน (อาจารย์) *', hintText: 'กดค้นหารายชื่ออาจารย์', border: OutlineInputBorder(), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white, elevation: 0, minimumSize: const Size(110, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                            icon: const Icon(Icons.person_search, size: 16),
                            label: const Text('ค้นหา', style: TextStyle(fontSize: 13)),
                            onPressed: () {
                              showTeacherSearchDialog(
                                context: context,
                                title: 'เลือกผู้ปฏิบัติงานแทน (อาจารย์)',
                                onSelected: (teacher) {
                                  setState(() {
                                    delegateCtrl.text = '${teacher['title'] ?? ''} ${teacher['first_name'] ?? ''} ${teacher['last_name'] ?? ''}'.trim();
                                  });
                                },
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                buildLeaveSectionCard(
                  title: '4. เอกสารหลักฐานประกอบการลา (เช่น ใบรับรองแพทย์ หรือเอกสารอื่นๆ)',
                  icon: Icons.attach_file_rounded,
                  color: Colors.deepOrange,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'แนบไฟล์ใบรับรองแพทย์ หรือเอกสารหลักฐานประกอบ (รองรับไฟล์ PDF, JPG, JPEG, PNG):',
                        style: TextStyle(fontSize: 12.5, color: Colors.grey),
                      ),
                      const SizedBox(height: 10),
                      if (attachmentName.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.orange.shade300),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.description, color: Colors.deepOrange, size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      attachmentName,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const Text('อัปโหลดไฟล์หลักฐานเรียบร้อยแล้ว', style: TextStyle(fontSize: 11, color: Colors.green)),
                                  ],
                                ),
                              ),
                              if (attachmentUrl.isNotEmpty)
                                IconButton(
                                  icon: const Icon(Icons.open_in_new, color: Colors.deepOrange, size: 20),
                                  tooltip: 'เปิดดูเอกสาร',
                                  onPressed: () async {
                                    await launchUrl(Uri.parse(attachmentUrl), mode: LaunchMode.externalApplication);
                                  },
                                ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                tooltip: 'ลบไฟล์',
                                onPressed: () {
                                  setState(() {
                                    attachmentUrl = '';
                                    attachmentName = '';
                                    attachmentBytes = null;
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: attachmentName.isNotEmpty ? Colors.grey.shade100 : Colors.deepOrange.shade50,
                              foregroundColor: attachmentName.isNotEmpty ? Colors.black87 : Colors.deepOrange.shade900,
                              elevation: 0,
                              side: BorderSide(color: attachmentName.isNotEmpty ? Colors.grey.shade300 : Colors.deepOrange.shade300),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: isUploadingAttachment
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.deepOrange))
                                : Icon(attachmentName.isNotEmpty ? Icons.change_circle_outlined : Icons.upload_file, size: 18),
                            label: Text(isUploadingAttachment ? 'กำลังอัปโหลด...' : (attachmentName.isNotEmpty ? 'เปลี่ยนไฟล์หลักฐาน' : 'เลือกไฟล์ใบรับรองแพทย์ / เอกสารหลักฐาน')),
                            onPressed: isUploadingAttachment ? null : _pickAndUploadAttachment,
                          ),
                          if (attachmentUrl.isNotEmpty)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.deepOrange.shade900,
                                side: BorderSide(color: Colors.deepOrange.shade400),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              icon: const Icon(Icons.visibility_outlined, size: 18),
                              label: const Text('ดูตัวอย่างหลักฐานที่แนบ'),
                              onPressed: () async {
                                await launchUrl(Uri.parse(attachmentUrl), mode: LaunchMode.externalApplication);
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange.shade800,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: Icon(widget.editingRequest != null ? Icons.save_rounded : Icons.send_rounded, size: 18),
                  label: Text(widget.editingRequest != null ? 'บันทึกการแก้ไข ($leaveCategory)' : 'ส่งคำขออนุมัติ ($leaveCategory)', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
                  onPressed: _confirmAndSubmit,
                ),
                const SizedBox(height: 26),
              ],
            ),
        previewChild: buildLiveLeavePaperPreview(
          isVacation: false,
          category: leaveCategory,
          fullName: fullNameCtrl.text,
          position: positionCtrl.text,
          faculty: facultyCtrl.text,
          reason: reasonCtrl.text,
          start: formatThaiDate(startDate),
          end: formatThaiDate(endDate),
          daysInt: calculatedDays,
          contact: [
            if (phoneCtrl.text.trim().isNotEmpty) 'โทร. ${phoneCtrl.text.trim()}',
            if (emailCtrl.text.trim().isNotEmpty) 'อีเมล: ${emailCtrl.text.trim()}',
          ].join(' | '),
          delegate: delegateCtrl.text,
          stats: widget.stats,
          attachmentName: attachmentName,
          attachmentBytes: attachmentBytes,
          attachmentUrl: attachmentUrl,
        ),
      ),
    );
  }
}

class VacationLeavePage extends StatefulWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic> stats;
  final Map<String, dynamic>? editingRequest;
  final Function(Map<String, dynamic>) onSubmit;

  const VacationLeavePage({
    super.key,
    required this.profile,
    required this.stats,
    this.editingRequest,
    required this.onSubmit,
  });

  @override
  State<VacationLeavePage> createState() => _VacationLeavePageState();
}

class _VacationLeavePageState extends State<VacationLeavePage> {
  DateTime? startDate;
  DateTime? endDate;
  int calculatedDays = 0;

  late TextEditingController fullNameCtrl;
  late TextEditingController positionCtrl;
  late TextEditingController facultyCtrl;
  late TextEditingController phoneCtrl;
  late TextEditingController emailCtrl;
  final delegateCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final req = widget.editingRequest;
    if (req != null) {
      fullNameCtrl = TextEditingController(text: (req['fullName'] ?? req['full_name'] ?? '').toString());
      positionCtrl = TextEditingController(text: getHighestPosition(req['position'] ?? 'อาจารย์'));
      facultyCtrl = TextEditingController(text: (req['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์').toString());
      startDate = parseThaiDate(req['start'] ?? req['start_date']);
      endDate = parseThaiDate(req['end'] ?? req['end_date']);
      calculatedDays = int.tryParse((req['days'] ?? '0').toString()) ?? calculateDays(startDate, endDate);
      delegateCtrl.text = (req['delegate'] ?? '').toString() == '-' ? '' : (req['delegate'] ?? '').toString();

      final rawContact = (req['contact'] ?? '').toString();
      String parsedPhone = (widget.profile['phone'] ?? '').toString();
      String parsedEmail = (widget.profile['email'] ?? '').toString();
      if (rawContact.isNotEmpty && rawContact != '-') {
        for (final part in rawContact.split('|')) {
          final p = part.trim();
          if (p.startsWith('โทร.')) {
            parsedPhone = p.replaceFirst('โทร.', '').trim();
          } else if (p.startsWith('อีเมล:')) {
            parsedEmail = p.replaceFirst('อีเมล:', '').trim();
          } else if (RegExp(r'^[0-9]+$').hasMatch(p)) {
            parsedPhone = p;
          }
        }
      }
      phoneCtrl = TextEditingController(text: parsedPhone);
      emailCtrl = TextEditingController(text: parsedEmail);
    } else {
      final name = '${widget.profile['title'] ?? ''} ${widget.profile['firstName'] ?? ''} ${widget.profile['lastName'] ?? ''}'.trim();
      fullNameCtrl = TextEditingController(text: name);
      positionCtrl = TextEditingController(text: getHighestPosition(widget.profile['position'] ?? 'อาจารย์', widget.profile['positions']));
      facultyCtrl = TextEditingController(text: widget.profile['faculty'] ?? '');
      phoneCtrl = TextEditingController(text: (widget.profile['phone'] ?? '').toString());
      emailCtrl = TextEditingController(text: (widget.profile['email'] ?? '').toString());
    }

    phoneCtrl.addListener(() { if (mounted) setState(() {}); });
    emailCtrl.addListener(() { if (mounted) setState(() {}); });
  }

  Map<String, int> _getVacationMetrics() {
    final rawWorkStart = widget.profile['workStartDate'] ?? widget.profile['work_start_date'] ?? appUserData['workStartDate'];
    final int wYears = int.tryParse((widget.profile['workYears'] ?? widget.profile['work_years'] ?? appUserData['workYears'] ?? 0).toString()) ?? 0;
    final int wMonths = int.tryParse((widget.profile['workMonths'] ?? widget.profile['work_months'] ?? appUserData['workMonths'] ?? 0).toString()) ?? 0;
    final ent = calculateVacationEntitlement(
      workStartDate: rawWorkStart,
      workYears: wYears,
      workMonths: wMonths,
    );
    final int maxTotal = ent['maxTotal'] ?? 20;
    final int quota = int.tryParse((widget.stats['vacation_quota'] ?? ent['quota'] ?? 10).toString()) ?? (ent['quota'] ?? 10);
    final int rawAccum = int.tryParse((widget.stats['vacation_accumulated'] ?? 0).toString()) ?? 0;
    final int accum = (rawAccum + quota > maxTotal) ? (maxTotal - quota).clamp(0, maxTotal) : rawAccum;
    final int used = int.tryParse((widget.stats['vacation_used'] ?? 0).toString()) ?? 0;
    final int totalEntitled = (accum + quota).clamp(0, maxTotal);
    return {
      'accum': accum,
      'quota': quota,
      'maxTotal': maxTotal,
      'used': used,
      'totalEntitled': totalEntitled,
      'remaining': totalEntitled - used,
      'workYears': wYears,
      'workMonths': wMonths,
    };
  }

  Widget _buildVacationTable() {
    final m = _getVacationMetrics();
    final accum = m['accum']!;
    final quota = m['quota']!;
    final maxTotal = m['maxTotal']!;
    final used = m['used']!;
    final totalEntitled = (accum + quota).clamp(0, maxTotal);
    final totalUsed = used + calculatedDays;
    final remaining = totalEntitled - totalUsed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'สถิติการลาในปีงบประมาณ พ.ศ. ${DateTime.now().year + 543}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(6)),
              child: Text('สิทธิรวม: $totalEntitled วัน', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.teal.shade900)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Table(
          border: TableBorder.all(color: Colors.grey.shade400, width: 1),
          columnWidths: const {
            0: const FlexColumnWidth(1),
            1: const FlexColumnWidth(1),
            2: const FlexColumnWidth(1),
            3: const FlexColumnWidth(1.15),
          },
          children: [
            TableRow(
              decoration: BoxDecoration(color: Colors.grey.shade100),
              children: const [
                Padding(padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4), child: Text('ลามาแล้ว\n(วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5))),
                Padding(padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4), child: Text('ลาครั้งนี้\n(วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5))),
                Padding(padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4), child: Text('รวมเป็น\n(วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5))),
                Padding(padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4), child: Text('คงเหลือวันลา\n(วันทำการ)', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5))),
              ],
            ),
            TableRow(
              children: [
                Padding(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4), child: Text(formatCellNumber(used), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13))),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  child: Text(
                    formatCellNumber(calculatedDays),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: calculatedDays > 0 ? Colors.teal.shade900 : Colors.black87),
                  ),
                ),
                Padding(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4), child: Text(formatCellNumber(totalUsed), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold))),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  child: Text(
                    remaining >= 0 ? formatCellNumber(remaining) : 'เกินสิทธิ',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: remaining >= 0 ? Colors.teal.shade900 : Colors.red.shade900),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  void _confirmAndSubmit() {
    final m = _getVacationMetrics();
    final int vacationRemaining = m['remaining']!;

    if (vacationRemaining <= 0) {
      showAppSnackBar(context, message: 'วันลาพักผ่อนของคุณหมดแล้ว (คงเหลือ 0 วัน)', isError: true);
      return;
    }
    if (calculatedDays > vacationRemaining) {
      showAppSnackBar(context, message: 'วันลาที่ขอ ($calculatedDays วัน) เกินกว่าวันลาพักผ่อนคงเหลือ ($vacationRemaining วัน)', isWarning: true);
      return;
    }
    if (fullNameCtrl.text.trim().isEmpty) {
      showAppSnackBar(context, message: 'ไม่พบข้อมูลผู้ขอในระบบ กรุณาตรวจสอบโปรไฟล์', isError: true);
      return;
    }
    if (startDate == null || endDate == null || calculatedDays <= 0) {
      showAppSnackBar(context, message: 'กรุณาเลือกช่วงเวลาการลาที่ถูกต้อง', isWarning: true);
      return;
    }
    if (phoneCtrl.text.trim().isEmpty) {
      showAppSnackBar(context, message: 'กรุณาระบุเบอร์โทรศัพท์ที่ติดต่อได้ระหว่างลา', isWarning: true);
      return;
    }
    if (delegateCtrl.text.trim().isEmpty) {
      showAppSnackBar(context, message: 'กรุณาเลือกผู้ปฏิบัติงานแทน (อาจารย์)', isWarning: true);
      return;
    }

    final contactStr = [
      if (phoneCtrl.text.trim().isNotEmpty) 'โทร. ${phoneCtrl.text.trim()}',
      if (emailCtrl.text.trim().isNotEmpty) 'อีเมล: ${emailCtrl.text.trim()}',
    ].join(' | ');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.help_outline, color: Color(0xFF1B5E20)),
            SizedBox(width: 8),
            Text('ยืนยันการยื่นแบบใบลาพักผ่อน', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('ประเภท: ลาพักผ่อนประจำปี', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('ระยะเวลา: ${formatThaiDate(startDate)} ถึง ${formatThaiDate(endDate)} ($calculatedDays วัน)'),
            Text('ผู้ปฏิบัติหน้าที่แทน: ${delegateCtrl.text}'),
            const Divider(height: 20),
            const Text('เมื่อส่งแล้ว คำร้องจะถูกส่งไปยัง "เจ้าหน้าที่บริหารงานทั่วไป" เพื่อตรวจสอบ', style: TextStyle(fontSize: 12.5, color: Colors.blueGrey)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white, elevation: 0),
            onPressed: () {
              Navigator.pop(ctx);
              widget.onSubmit({
                'id': widget.editingRequest != null ? widget.editingRequest!['id'] : DateTime.now().millisecondsSinceEpoch.toString(),
                'fullName': fullNameCtrl.text,
                'faculty': facultyCtrl.text,
                'position': positionCtrl.text,
                'isVacation': true,
                'isTrip': false,
                'category': 'ลาพักผ่อน',
                'reason': 'ลาพักผ่อนประจำปี',
                'start': formatThaiDate(startDate),
                'end': formatThaiDate(endDate),
                'days': '$calculatedDays',
                'contact': contactStr.isNotEmpty ? contactStr : '-',
                'delegate': delegateCtrl.text.isNotEmpty ? delegateCtrl.text : '-',
                'lastStart': '-',
                'lastEnd': '-',
                'lastDays': '-',
                'currentStage': 0,
                'status': 'กำลังดำเนินการ',
                'signers': <String, dynamic>{},
              });
              Navigator.pop(context);
              showAppSnackBar(context, message: 'ส่งคำขออนุมัติการลาพักผ่อนเรียบร้อยแล้ว');
            },
            child: const Text('ยืนยันส่งคำขอ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: buildCustomFormAppBar(
        context: context,
        title: 'แบบใบลาพักผ่อน',
        subtitle: 'ระบบสารสนเทศบุคลากรระดับคณะ • มหาวิทยาลัยราชภัฏชัยภูมิ',
        icon: Icons.beach_access_rounded,
        gradientColors: const [Color(0xFF0F766E), Color(0xFF14B8A6)],
        badgeText: 'ใบลาพักผ่อน',
      ),
      body: buildResponsiveSplitForm(
        formChild: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
                SizedBox(
                  width: double.infinity,
                  child: Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey.shade200)),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('แบบใบลาพักผ่อน', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(8)),
                                child: Text('วันที่: ${today.day} ${thaiMonths[today.month]} ${today.year + 543}', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal.shade900, fontSize: 12)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text('เขียนที่: มหาวิทยาลัยราชภัฏชัยภูมิ', style: TextStyle(color: Colors.grey, fontSize: 12.5)),
                          const Text('เรียน: อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ', style: TextStyle(color: Colors.grey, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                buildLeaveSectionCard(
                  title: '1. ข้อมูลผู้ขออนุญาตลา',
                  icon: Icons.person_outline_rounded,
                  color: Colors.blueGrey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: fullNameCtrl,
                        readOnly: true,
                        decoration: const InputDecoration(labelText: 'ข้าพเจ้า (ชื่อ-นามสกุล)', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F5F9), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(child: TextFormField(controller: positionCtrl, readOnly: true, decoration: const InputDecoration(labelText: 'ตำแหน่ง', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F5F9), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)))),
                          const SizedBox(width: 12),
                          Expanded(child: TextFormField(controller: facultyCtrl, readOnly: true, decoration: const InputDecoration(labelText: 'สังกัด', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F5F9), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)))),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                buildLeaveSectionCard(
                  title: '2. รายละเอียดช่วงเวลาขอลาพักผ่อน',
                  icon: Icons.beach_access_rounded,
                  color: Colors.teal.shade800,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.teal.shade50.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.teal.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.info_outline, size: 18, color: Colors.teal.shade800),
                                const SizedBox(width: 8),
                                Text(
                                  'ข้อมูลสิทธิวันลาพักผ่อนประจำปีงบประมาณ พ.ศ. ${DateTime.now().year + 543}',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.teal.shade900),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Builder(
                              builder: (context) {
                                final m = _getVacationMetrics();
                                final durationTxt = formatWorkDurationText(
                                  workStartDate: widget.profile['workStartDate'] ?? widget.profile['work_start_date'] ?? appUserData['workStartDate'],
                                  workYears: m['workYears']!,
                                  workMonths: m['workMonths']!,
                                );
                                return Text(
                                  '• อายุงานราชการ: $durationTxt (เกณฑ์เพดานสะสมรวมสูงสุดไม่เกิน ${m['maxTotal']} วันทำการ)\n'
                                  '• มีวันลาพักผ่อนสะสมยกยอดมา  ${m['accum']}  วันทำการ\n'
                                  '• มีสิทธิลาพักผ่อนประจำปีนี้อีก  ${m['quota']}  วันทำการ\n'
                                  '• รวมเป็นสิทธิวันลาทั้งสิ้น  ${m['totalEntitled']}  วันทำการ\n'
                                  '• ลาไปแล้วในปีนี้  ${m['used']}  วันทำการ  |  คงเหลือวันลาสุทธิ  ${m['remaining']}  วันทำการ',
                                  style: TextStyle(fontSize: 12.5, color: Colors.teal.shade900, height: 1.55),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      const Text('ช่วงเวลาที่ขอลา *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 8),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 500;
                          final startBtn = OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                            icon: const Icon(Icons.calendar_today, size: 16),
                            label: Text(startDate == null ? 'ตั้งแต่วันที่ *' : formatThaiDate(startDate), overflow: TextOverflow.ellipsis),
                            onPressed: () async {
                              final picked = await showDatePicker(context: context, initialDate: startDate ?? DateTime.now(), firstDate: DateTime(2025), lastDate: DateTime(2035));
                              if (picked != null) {
                                setState(() {
                                  startDate = picked;
                                  calculatedDays = calculateDays(startDate, endDate);
                                });
                              }
                            },
                          );

                          final endBtn = OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                            icon: const Icon(Icons.event, size: 16),
                            label: Text(endDate == null ? 'ถึงวันที่ *' : formatThaiDate(endDate), overflow: TextOverflow.ellipsis),
                            onPressed: () async {
                              final picked = await showDatePicker(context: context, initialDate: endDate ?? (startDate ?? DateTime.now()), firstDate: startDate ?? DateTime(2025), lastDate: DateTime(2035));
                              if (picked != null) {
                                setState(() {
                                  endDate = picked;
                                  calculatedDays = calculateDays(startDate, endDate);
                                });
                              }
                            },
                          );

                          final badgeBox = Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(color: Colors.teal.shade50, border: Border.all(color: Colors.teal.shade300), borderRadius: BorderRadius.circular(8)),
                            alignment: Alignment.center,
                            child: Text(calculatedDays > 0 ? 'มีกำหนด: $calculatedDays วัน' : 'ยังไม่เลือกวัน', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal.shade900, fontSize: 13)),
                          );

                          if (isNarrow) {
                            return Column(children: [Row(children: [Expanded(child: startBtn), const SizedBox(width: 8), Expanded(child: endBtn)]), const SizedBox(height: 8), SizedBox(width: double.infinity, child: badgeBox)]);
                          }
                          return Row(children: [Expanded(flex: 3, child: startBtn), const SizedBox(width: 8), Expanded(flex: 3, child: endBtn), const SizedBox(width: 8), Expanded(flex: 2, child: badgeBox)]);
                        },
                      ),
                      const SizedBox(height: 16),
                      const Divider(height: 1),
                      const SizedBox(height: 14),

                      _buildVacationTable(),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                buildLeaveSectionCard(
                  title: '3. ช่องทางติดต่อและมอบหมายภาระงาน',
                  icon: Icons.contact_phone_outlined,
                  color: Colors.teal,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: phoneCtrl,
                              maxLength: 10,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(labelText: 'เบอร์โทรศัพท์ที่ติดต่อได้ *', border: OutlineInputBorder(), counterText: '', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(labelText: 'อีเมลติดต่อ', border: OutlineInputBorder(), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              readOnly: true,
                              controller: delegateCtrl,
                              decoration: const InputDecoration(labelText: 'ผู้ดูแลปฏิบัติงานแทน (อาจารย์) *', hintText: 'กดค้นหารายชื่ออาจารย์', border: OutlineInputBorder(), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white, elevation: 0, minimumSize: const Size(110, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                            icon: const Icon(Icons.person_search, size: 16),
                            label: const Text('ค้นหา', style: TextStyle(fontSize: 13)),
                            onPressed: () {
                              showTeacherSearchDialog(
                                context: context,
                                title: 'เลือกผู้ปฏิบัติงานแทน (อาจารย์)',
                                onSelected: (teacher) {
                                  setState(() {
                                    delegateCtrl.text = '${teacher['title'] ?? ''} ${teacher['first_name'] ?? ''} ${teacher['last_name'] ?? ''}'.trim();
                                  });
                                },
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F766E),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: Icon(widget.editingRequest != null ? Icons.save_rounded : Icons.send_rounded, size: 18),
                  label: Text(widget.editingRequest != null ? 'บันทึกการแก้ไขใบลาพักผ่อน' : 'ส่งคำขออนุมัติการลาพักผ่อน', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
                  onPressed: _confirmAndSubmit,
                ),
                const SizedBox(height: 26),
              ],
            ),
        previewChild: buildLiveLeavePaperPreview(
          isVacation: true,
          category: 'ลาพักผ่อน',
          fullName: fullNameCtrl.text,
          position: positionCtrl.text,
          faculty: facultyCtrl.text,
          reason: 'ลาพักผ่อนประจำปี',
          start: formatThaiDate(startDate),
          end: formatThaiDate(endDate),
          daysInt: calculatedDays,
          contact: [
            if (phoneCtrl.text.trim().isNotEmpty) 'โทร. ${phoneCtrl.text.trim()}',
            if (emailCtrl.text.trim().isNotEmpty) 'อีเมล: ${emailCtrl.text.trim()}',
          ].join(' | '),
          delegate: delegateCtrl.text,
          stats: widget.stats,
          attachmentName: '',
        ),
      ),
    );
  }
}

// Aliases เพื่อความเข้ากันได้
class SickLeavePage extends StatelessWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic> stats;
  final Function(Map<String, dynamic>) onSubmit;

  const SickLeavePage({super.key, required this.profile, required this.stats, required this.onSubmit});

  @override
  Widget build(BuildContext context) {
    return SickOrPersonalLeavePage(profile: profile, stats: stats, initialCategory: 'ลาป่วย', onSubmit: onSubmit);
  }
}

class PersonalOrVacationLeavePage extends StatelessWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic> stats;
  final String initialCategory;
  final Function(Map<String, dynamic>) onSubmit;

  const PersonalOrVacationLeavePage({super.key, required this.profile, required this.stats, this.initialCategory = 'ลากิจส่วนตัว', required this.onSubmit});

  @override
  Widget build(BuildContext context) {
    if (initialCategory == 'ลาพักผ่อน') {
      return VacationLeavePage(profile: profile, stats: stats, onSubmit: onSubmit);
    }
    return SickOrPersonalLeavePage(profile: profile, stats: stats, initialCategory: 'ลากิจส่วนตัว', onSubmit: onSubmit);
  }
}

class OfficialTripPage extends StatefulWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic> stats;
  final bool isWithExpense;
  final Map<String, dynamic>? editingRequest;
  final Function(Map<String, dynamic>) onSubmit;

  const OfficialTripPage({
    super.key,
    required this.profile,
    required this.stats,
    required this.isWithExpense,
    this.editingRequest,
    required this.onSubmit,
  });

  @override
  State<OfficialTripPage> createState() => _OfficialTripPageState();
}

class _OfficialTripPageState extends State<OfficialTripPage> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController fullNameCtrl;
  late final TextEditingController positionCtrl;
  late final TextEditingController facultyCtrl;

  final titleCtrl = TextEditingController();
  final locationCtrl = TextEditingController();
  
  DateTime? startDate;
  DateTime? endDate;
  int calculatedDays = 0;

  String transportType = 'รถยนต์ส่วนบุคคล';
  final licensePlateCtrl = TextEditingController();

  final List<TextEditingController> refDocControllers = [];

  final distanceCtrl = TextEditingController();
  final allowanceRateCtrl = TextEditingController();
  final roomRateCtrl = TextEditingController();
  final roomCountCtrl = TextEditingController();
  final nightsCountCtrl = TextEditingController();

  String budgetType = 'งบประมาณแผ่นดิน';
  late String fiscalYear;

  bool hasProjectFunding = false;
  final projectFundingCtrl = TextEditingController();

  final List<Map<String, TextEditingController>> otherExpenseItems = [];

  List<Map<String, dynamic>> travelers = [];

  String mapImageUrl = '';
  Uint8List? mapImageBytes;
  bool isUploadingMap = false;

  String attachmentUrl = '';
  String attachmentName = '';
  Uint8List? attachmentBytes;
  bool isUploadingAttachment = false;

  @override
  void initState() {
    super.initState();
    final req = widget.editingRequest;

    final myName = req != null 
        ? (req['fullName'] ?? req['full_name'] ?? '') 
        : '${widget.profile['title'] ?? ''} ${widget.profile['firstName'] ?? ''} ${widget.profile['lastName'] ?? ''}'.trim();
    fullNameCtrl = TextEditingController(text: myName);
    positionCtrl = TextEditingController(text: req != null ? getHighestPosition(req['position'] ?? 'อาจารย์') : getHighestPosition(widget.profile['position'] ?? 'อาจารย์', widget.profile['positions']));
    facultyCtrl = TextEditingController(text: req != null ? (req['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์') : (widget.profile['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์'));

    bool loadedTravelers = false;

    if (req != null) {
      titleCtrl.text = req['reason'] ?? '';
      locationCtrl.text = req['location'] ?? '';
      startDate = parseThaiDate(req['start'] ?? req['start_date']);
      endDate = parseThaiDate(req['end'] ?? req['end_date']);
      calculatedDays = int.tryParse((req['days'] ?? '1').toString()) ?? calculateDays(startDate, endDate);
      transportType = req['transport'] ?? 'รถยนต์ส่วนบุคคล';
      licensePlateCtrl.text = req['licensePlate'] ?? req['license_plate'] ?? '';

      budgetType = req['budgetSourceType'] ?? req['budget_source_type'] ?? 'งบประมาณแผ่นดิน';
      final fyRaw = (req['fiscalYear'] ?? req['fiscal_year'] ?? '').toString().trim();
      fiscalYear = fyRaw.isNotEmpty ? fyRaw : '${DateTime.now().year + 543}';

      double distVal = double.tryParse((req['distanceKm'] ?? req['distance_km'] ?? 0).toString()) ?? 0;
      double allowRateVal = 0;
      double roomRateVal = 0;
      int roomsVal = 0;
      int nightsVal = 0;

      final rawExp = req['expenseItems'] ?? req['expense_items'];
      if (rawExp is List) {
        for (final it in rawExp) {
          if (it is Map) {
            if (it.containsKey('travelers') && it['travelers'] is List) {
              final tList = it['travelers'] as List;
              if (tList.isNotEmpty) {
                travelers = tList.map((e) => Map<String, dynamic>.from(e as Map)).toList();
                loadedTravelers = true;
              }
            }
            if (it.containsKey('__meta__') && it['__meta__'] is Map) {
              final m = it['__meta__'] as Map;
              allowRateVal = double.tryParse((m['allowanceRate'] ?? 0).toString()) ?? 0;
              roomRateVal = double.tryParse((m['roomRate'] ?? 0).toString()) ?? 0;
              roomsVal = int.tryParse((m['roomCount'] ?? 0).toString()) ?? 0;
              nightsVal = int.tryParse((m['nightsCount'] ?? 0).toString()) ?? 0;
              if (distVal == 0) {
                distVal = double.tryParse((m['distanceKm'] ?? 0).toString()) ?? 0;
              }
              final pName = (m['projectFundingName'] ?? '').toString().trim();
              if (pName.isNotEmpty) {
                hasProjectFunding = true;
                projectFundingCtrl.text = pName;
              }
              if (m['otherExpenses'] is List) {
                for (final oe in (m['otherExpenses'] as List)) {
                  if (oe is Map) {
                    otherExpenseItems.add({
                      'name': TextEditingController(text: (oe['name'] ?? '').toString()),
                      'amount': TextEditingController(text: (oe['amount'] ?? '').toString()),
                    });
                  }
                }
              }
            }
          }
        }
      }

      if (loadedTravelers && travelers.isNotEmpty) {
        final firstT = travelers.first;
        final double tAllow = double.tryParse((firstT['allowance'] ?? 0).toString()) ?? 0;
        final double tRoom = double.tryParse((firstT['accommodation'] ?? 0).toString()) ?? 0;
        final double tTrans = double.tryParse((firstT['transport'] ?? 0).toString()) ?? 0;
        final double tOther = double.tryParse((firstT['other'] ?? 0).toString()) ?? 0;

        if (allowRateVal == 0 && tAllow > 0 && calculatedDays > 0) {
          allowRateVal = tAllow / calculatedDays;
        }
        if (roomRateVal == 0 && tRoom > 0) {
          roomRateVal = tRoom;
          if (roomsVal == 0) roomsVal = 1;
          if (nightsVal == 0) nightsVal = 1;
        }
        if (distVal == 0 && tTrans > 0) {
          distVal = tTrans / 8.0;
        }
        if (otherExpenseItems.isEmpty && tOther > 0) {
          otherExpenseItems.add({
            'name': TextEditingController(text: 'ค่าใช้จ่ายอื่น ๆ'),
            'amount': TextEditingController(text: tOther.toStringAsFixed(0)),
          });
        }
      }

      distanceCtrl.text = distVal > 0 ? distVal.toStringAsFixed(distVal % 1 == 0 ? 0 : 1) : '';
      allowanceRateCtrl.text = allowRateVal > 0 ? allowRateVal.toStringAsFixed(0) : '';
      roomRateCtrl.text = roomRateVal > 0 ? roomRateVal.toStringAsFixed(0) : '';
      roomCountCtrl.text = roomsVal > 0 ? '$roomsVal' : '';
      nightsCountCtrl.text = nightsVal > 0 ? '$nightsVal' : '';

      final rawSigners = (req['signers'] as Map<dynamic, dynamic>?) ?? {};
      final sigAttachUrl = (rawSigners['attachment']?['url'] ?? '').toString().trim();
      final sigAttachName = (rawSigners['attachment']?['name'] ?? '').toString().trim();

      mapImageUrl = (req['routeMapUrl'] ?? req['route_map_url'] ?? '').toString().trim();
      attachmentUrl = (req['attachmentUrl'] ?? req['attachment_url'] ?? sigAttachUrl).toString().trim();
      attachmentName = (req['attachmentName'] ?? req['attachment_name'] ?? sigAttachName).toString().trim();
      if (attachmentUrl.isNotEmpty && attachmentName.isEmpty) {
        attachmentName = 'เอกสารแนบเดิม';
      }

      final rawRef = (req['refDocumentTitle'] ?? req['ref_document_title'] ?? '').toString();
      if (rawRef.isNotEmpty) {
        final parts = rawRef.split(' | ');
        for (var p in parts) {
          refDocControllers.add(TextEditingController(text: p));
        }
      }
    } else {
      final currentThaiYear = DateTime.now().year + 543;
      fiscalYear = (DateTime.now().month >= 10) ? '${currentThaiYear + 1}' : '$currentThaiYear';
    }

    if (refDocControllers.isEmpty) {
      refDocControllers.add(TextEditingController());
      if (widget.isWithExpense) {
        refDocControllers.add(TextEditingController());
      }
    }

    if (!loadedTravelers) {
      travelers.add({
        'name': myName,
        'days': calculatedDays,
        'allowance': 0.0,
        'accommodation': 0.0,
        'transport': 0.0,
        'other': 0.0,
        'total': 0.0,
        'isCustom': false,
      });
    }

    titleCtrl.addListener(() { if (mounted) setState(() {}); });
    locationCtrl.addListener(() { if (mounted) setState(() {}); });
    licensePlateCtrl.addListener(() { if (mounted) setState(() {}); });
    projectFundingCtrl.addListener(() { if (mounted) setState(() {}); });
    for (final c in refDocControllers) {
      c.addListener(() { if (mounted) setState(() {}); });
    }
  }

  void _addRefDocRow() {
    final ctrl = TextEditingController();
    ctrl.addListener(() { if (mounted) setState(() {}); });
    setState(() => refDocControllers.add(ctrl));
  }

  void _removeRefDocRow(int index) {
    if (refDocControllers.length > 1) {
      setState(() => refDocControllers.removeAt(index));
    }
  }

  List<String> _collectRefDocs() {
    List<String> list = [];
    for (var ctrl in refDocControllers) {
      final text = ctrl.text.trim();
      if (text.isNotEmpty) list.add(text);
    }
    return list;
  }

  void _addOtherExpenseRow() {
    setState(() {
      otherExpenseItems.add({
        'name': TextEditingController(),
        'amount': TextEditingController(),
      });
      _recalculateTravelers();
    });
  }

  void _removeOtherExpenseRow(int index) {
    setState(() {
      otherExpenseItems.removeAt(index);
      _recalculateTravelers();
    });
  }

  double _calculateTotalOtherExpenses() {
    double sum = 0.0;
    for (var item in otherExpenseItems) {
      final amt = double.tryParse(item['amount']?.text.trim() ?? '') ?? 0.0;
      sum += amt;
    }
    return sum;
  }

  void _recalculateTravelers() {
    final double dist = double.tryParse(distanceCtrl.text.trim()) ?? 0;
    final double allowRate = double.tryParse(allowanceRateCtrl.text.trim()) ?? 0;
    final double roomRate = double.tryParse(roomRateCtrl.text.trim()) ?? 0;
    final int rooms = int.tryParse(roomCountCtrl.text.trim()) ?? 0;
    final int nights = int.tryParse(nightsCountCtrl.text.trim()) ?? 0;
    final double baseOther = _calculateTotalOtherExpenses();

    final double fuelTotal = dist * 4 * 2;
    final double roomTotal = roomRate * rooms * nights;

    for (int i = 0; i < travelers.length; i++) {
      final t = travelers[i];
      if (t['isCustom'] != true) {
        final allowVal = allowRate * calculatedDays;
        final roomVal = (i == 0) ? roomTotal : 0.0;
        final fuelVal = (i == 0) ? fuelTotal : 0.0;
        final otherVal = (i == 0) ? baseOther : 0.0;

        t['days'] = calculatedDays;
        t['allowance'] = allowVal;
        t['accommodation'] = roomVal;
        t['transport'] = fuelVal;
        t['other'] = otherVal;
        t['total'] = allowVal + roomVal + fuelVal + otherVal;
      }
    }
  }

  void _addTravelerDialog() async {
    List<Map<String, dynamic>> teacherList = [];
    try {
      final res = await supabase.from('profiles').select().ilike('role', '%อาจารย์%');
      teacherList = List<Map<String, dynamic>>.from(res)
          .where((t) => t['is_active'] != false)
          .toList();
    } catch (e) {
      debugPrint('Error fetching teachers: $e');
    }

    if (!mounted) return;

    final existingNames = travelers.map((t) => (t['name'] ?? '').toString().trim().toLowerCase()).toSet();

    showDialog(
      context: context,
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final filtered = teacherList.where((t) {
              final fullName = '${t['title'] ?? ''} ${t['first_name'] ?? ''} ${t['last_name'] ?? ''}'.trim().toLowerCase();
              final id = (t['id'] ?? '').toString().toLowerCase();

              if (existingNames.contains(fullName)) {
                return false;
              }

              final q = query.trim().toLowerCase();
              if (q.isEmpty) return true;
              return id.contains(q) || fullName.contains(q);
            }).toList();

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Row(
                children: [
                  Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF1B5E20)),
                  SizedBox(width: 8),
                  Text('เลือกผู้ร่วมเดินทาง (ไม่แสดงคนที่เลือกแล้ว)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ],
              ),
              content: SizedBox(
                width: 500,
                height: 400,
                child: Column(
                  children: [
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'พิมพ์รหัสพนักงาน หรือชื่อ-นามสกุล...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onChanged: (val) => setDialogState(() => query = val),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(child: Text('ไม่พบบุคลากร หรือทุกคนถูกเลือกในตารางแล้ว', style: TextStyle(color: Colors.grey)))
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (context, index) => const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final item = filtered[index];
                                final teacherName = '${item['title'] ?? ''} ${item['first_name'] ?? ''} ${item['last_name'] ?? ''}'.trim();
                                final empId = item['id'] ?? '';
                                final faculty = item['faculty'] ?? '';

                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  leading: const CircleAvatar(
                                    backgroundColor: Color(0xFFE8F5E9),
                                    child: Icon(Icons.person, color: Color(0xFF1B5E20), size: 20),
                                  ),
                                  title: Text(teacherName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                                  subtitle: Text('รหัส: $empId | $faculty', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
                                  trailing: const Icon(Icons.add_circle_outline, color: Color(0xFF1B5E20), size: 20),
                                  onTap: () {
                                    setState(() {
                                      travelers.add({
                                        'name': teacherName,
                                        'days': calculatedDays,
                                        'allowance': 0.0,
                                        'accommodation': 0.0,
                                        'transport': 0.0,
                                        'other': 0.0,
                                        'total': 0.0,
                                        'isCustom': false,
                                      });
                                      _recalculateTravelers();
                                    });
                                    Navigator.pop(ctx);
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
              ],
            );
          },
        );
      },
    );
  }

  void _editTravelerRowDialog(int index) {
    final t = travelers[index];
    final nameEditCtrl = TextEditingController(text: (t['name'] ?? '').toString());
    final daysEditCtrl = TextEditingController(text: '${t['days'] ?? calculatedDays}');
    final allowEditCtrl = TextEditingController(text: '${(t['allowance'] ?? 0).toInt()}');
    final roomEditCtrl = TextEditingController(text: '${(t['accommodation'] ?? 0).toInt()}');
    final transEditCtrl = TextEditingController(text: '${(t['transport'] ?? 0).toInt()}');
    final otherEditCtrl = TextEditingController(text: '${(t['other'] ?? 0).toInt()}');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.edit_note_rounded, color: Color(0xFF1B5E20)),
            const SizedBox(width: 8),
            Expanded(child: Text('แก้ไขค่าใช้จ่าย: ${t['name']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameEditCtrl,
                  decoration: const InputDecoration(labelText: 'ชื่อ-สกุล', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: daysEditCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'จำนวนวัน', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: allowEditCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'เบี้ยเลี้ยง (บาท)', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: roomEditCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'ค่าที่พัก (บาท)', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: transEditCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'ค่าพาหนะ (บาท)', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: otherEditCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'ค่าใช้จ่ายอื่น ๆ (บาท)', border: OutlineInputBorder(), isDense: true),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                t['isCustom'] = false;
                _recalculateTravelers();
              });
              Navigator.pop(ctx);
            },
            child: const Text('รีเซ็ตคำนวณอัตโนมัติ', style: TextStyle(color: Colors.orange)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white),
            onPressed: () {
              final d = int.tryParse(daysEditCtrl.text.trim()) ?? calculatedDays;
              final a = double.tryParse(allowEditCtrl.text.trim()) ?? 0.0;
              final r = double.tryParse(roomEditCtrl.text.trim()) ?? 0.0;
              final tr = double.tryParse(transEditCtrl.text.trim()) ?? 0.0;
              final o = double.tryParse(otherEditCtrl.text.trim()) ?? 0.0;

              setState(() {
                t['name'] = nameEditCtrl.text.trim();
                t['days'] = d;
                t['allowance'] = a;
                t['accommodation'] = r;
                t['transport'] = tr;
                t['other'] = o;
                t['total'] = a + r + tr + o;
                t['isCustom'] = true;
              });
              Navigator.pop(ctx);
            },
            child: const Text('บันทึก'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndUploadMap() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
      if (result != null && result.files.single.bytes != null) {
        final bytes = result.files.single.bytes!;
        final ext = result.files.single.extension ?? 'jpg';
        final path = 'map_${DateTime.now().millisecondsSinceEpoch}.$ext';

        setState(() {
          isUploadingMap = true;
          mapImageBytes = bytes;
        });

        final url = await SupabaseDataService.uploadStorageFile(
          bucket: 'trip_maps',
          path: path,
          bytes: bytes,
        );

        setState(() {
          isUploadingMap = false;
          if (url != null) mapImageUrl = url;
        });

        if (mounted) showAppSnackBar(context, message: 'แนบรูปภาพแผนที่ระยะทางสำเร็จ');
      }
    } catch (e) {
      setState(() => isUploadingMap = false);
      if (mounted) showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการอัปโหลดแผนที่: $e', isError: true);
    }
  }

  Future<void> _pickAndUploadAttachment() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
      );
      if (result != null && result.files.single.bytes != null) {
        final file = result.files.single;
        final bytes = file.bytes!;
        final originalName = file.name;
        final ext = file.extension ?? 'pdf';
        final empId = widget.profile['employeeId'] ?? 'user';
        final safePath = '${empId}_trip_doc_${DateTime.now().millisecondsSinceEpoch}.$ext';

        setState(() {
          isUploadingAttachment = true;
          attachmentBytes = bytes;
          attachmentName = originalName;
        });

        final url = await SupabaseDataService.uploadStorageFile(
          bucket: 'contracts',
          path: safePath,
          bytes: bytes,
        );

        setState(() {
          isUploadingAttachment = false;
          if (url != null) attachmentUrl = url;
        });

        if (mounted) showAppSnackBar(context, message: 'แนบเอกสารโครงการ/หนังสือเชิญสำเร็จ');
      }
    } catch (e) {
      setState(() => isUploadingAttachment = false);
      if (mounted) showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการอัปโหลด: $e', isError: true);
    }
  }

  Widget _buildTravelersAndSummarySection() {
    _recalculateTravelers();

    double sumAllowance = 0;
    double sumAccommodation = 0;
    double sumTransport = 0;
    double sumOther = 0;
    double grandTotal = 0;

    for (final t in travelers) {
      sumAllowance += double.tryParse((t['allowance'] ?? 0).toString()) ?? 0;
      sumAccommodation += double.tryParse((t['accommodation'] ?? 0).toString()) ?? 0;
      sumTransport += double.tryParse((t['transport'] ?? 0).toString()) ?? 0;
      sumOther += double.tryParse((t['other'] ?? 0).toString()) ?? 0;
      grandTotal += double.tryParse((t['total'] ?? 0).toString()) ?? 0;
    }

    final int travelerCount = travelers.length;
    final double dist = double.tryParse(distanceCtrl.text.trim()) ?? 0;
    final double allowRate = double.tryParse(allowanceRateCtrl.text.trim()) ?? (calculatedDays > 0 && travelerCount > 0 && sumAllowance > 0 ? sumAllowance / (travelerCount * calculatedDays) : 0);
    final double roomRate = double.tryParse(roomRateCtrl.text.trim()) ?? 0;
    final int rooms = int.tryParse(roomCountCtrl.text.trim()) ?? (sumAccommodation > 0 ? 1 : 0);
    final int nights = int.tryParse(nightsCountCtrl.text.trim()) ?? (sumAccommodation > 0 ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF86EFAC)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.summarize_rounded, color: Color(0xFF15803D), size: 20),
                  SizedBox(width: 8),
                  Text(
                    'สรุปรายการงบประมาณ (เชื่อมโยงตามตารางด้านล่างและแสดงในบันทึกข้อความ):',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF15803D)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '1. ค่าเบี้ยเลี้ยงอาจารย์: ${sumAllowance > 0 ? "($travelerCount คน x ${allowRate.toStringAsFixed(0)} บาท x $calculatedDays วัน) เป็นเงิน ${sumAllowance.toStringAsFixed(0)} บาท" : "- บาท"}',
                style: const TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 3),
              Text(
                '2. ค่าที่พัก: ${sumAccommodation > 0 ? "(${roomRate > 0 ? roomRate.toStringAsFixed(0) : sumAccommodation.toStringAsFixed(0)} บาท x ${rooms > 0 ? rooms : 1} ห้อง x ${nights > 0 ? nights : 1} คืน) เป็นเงิน ${sumAccommodation.toStringAsFixed(0)} บาท" : "- บาท"}',
                style: const TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 3),
              Text(
                '3. ค่าน้ำมันเชื้อเพลิง: ${sumTransport > 0 ? "(${dist > 0 ? dist.toStringAsFixed(0) : (sumTransport / 8).toStringAsFixed(0)} กิโลเมตร x 4 บาท x 2 ไป-กลับ) เป็นเงิน ${sumTransport.toStringAsFixed(0)} บาท" : "- บาท"}',
                style: const TextStyle(fontSize: 12.5),
              ),
              if (sumOther > 0) ...[
                const SizedBox(height: 3),
                Text('4. ค่าใช้จ่ายอื่น ๆ: เป็นเงิน ${sumOther.toStringAsFixed(0)} บาท', style: const TextStyle(fontSize: 12.5)),
              ],
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('ยอดขอเบิกงบประมาณรวมทั้งสิ้น:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Text('${grandTotal.toStringAsFixed(0)} บาท', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
                ],
              ),
              const SizedBox(height: 2),
              Text('ยอดตัวอักษร: ${formatThaiBaht(grandTotal)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.green.shade900)),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'ตารางประมาณการค่าใช้จ่ายรายบุคคล (สอดคล้องกับเอกสาร CPRU-001):',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white, elevation: 0, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
              icon: const Icon(Icons.person_add_alt_1, size: 16),
              label: const Text('เพิ่มผู้ร่วมเดินทาง', style: TextStyle(fontSize: 12)),
              onPressed: _addTravelerDialog,
            ),
          ],
        ),
        const SizedBox(height: 8),

        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 640),
            child: Table(
              border: TableBorder.all(color: Colors.grey.shade400, width: 1),
              columnWidths: const {
                0: const FlexColumnWidth(0.6),
            1: const FlexColumnWidth(2.2),
            2: const FlexColumnWidth(0.8),
            3: const FlexColumnWidth(1.1),
            4: const FlexColumnWidth(1.1),
            5: const FlexColumnWidth(1.1),
            6: const FlexColumnWidth(0.7),
            7: const FlexColumnWidth(1.2),
            8: const FlexColumnWidth(0.9),
          },
          children: [
            TableRow(
              decoration: BoxDecoration(color: Colors.grey.shade200),
              children: const [
                Padding(padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: Text('ที่', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Padding(padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: Text('ชื่อ-สกุล', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Padding(padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: Text('วัน', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5))),
                Padding(padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: Text('เบี้ยเลี้ยง', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Padding(padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: Text('ที่พัก', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Padding(padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: Text('พาหนะ', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Padding(padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: Text('อื่น ๆ', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Padding(padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: Text('รวม', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Padding(padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: Text('จัดการ', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
              ],
            ),
            for (int i = 0; i < travelers.length; i++)
              TableRow(
                children: [
                  Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text('${i + 1}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                  Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4), child: Text((travelers[i]['name'] ?? '').toString(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
                  Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text('$calculatedDays', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                  Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatPdfCell(travelers[i]['allowance']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                  Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatPdfCell(travelers[i]['accommodation']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                  Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatPdfCell(travelers[i]['transport']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                  Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatPdfCell(travelers[i]['other']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                  Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(formatPdfCell(travelers[i]['total']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF15803D)))),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 16, color: Colors.indigo),
                          tooltip: 'แก้ไขแถวนี้',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => _editTravelerRowDialog(i),
                        ),
                        if (i > 0) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                            tooltip: 'ลบผู้ร่วมเดินทาง',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              setState(() {
                                travelers.removeAt(i);
                                _recalculateTravelers();
                              });
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            TableRow(
              decoration: BoxDecoration(color: Colors.green.shade50),
              children: [
                const SizedBox(),
                const Padding(padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4), child: Text('รวมทั้งสิ้น', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text('$calculatedDays', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(sumAllowance > 0 ? sumAllowance.toStringAsFixed(0) : '-', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(sumAccommodation > 0 ? sumAccommodation.toStringAsFixed(0) : '-', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(sumTransport > 0 ? sumTransport.toStringAsFixed(0) : '-', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(sumOther > 0 ? sumOther.toStringAsFixed(0) : '-', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(grandTotal > 0 ? grandTotal.toStringAsFixed(0) : '-', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF15803D)))),
                const SizedBox(),
              ],
            ),
          ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLiveTripPreview() {
    _recalculateTravelers();
    final today = DateTime.now();
    final todayThai = '${today.day} ${thaiMonths[today.month]} ${today.year + 543}';
    final refDocs = _collectRefDocs();

    final String teacherName = fullNameCtrl.text.trim().isNotEmpty ? fullNameCtrl.text.trim() : '-';
    final String pos = getHighestPosition(positionCtrl.text.trim());
    final String fac = facultyCtrl.text.trim().isNotEmpty ? facultyCtrl.text.trim() : 'คณะศิลปศาสตร์และวิทยาศาสตร์';
    final String dept = (widget.editingRequest?['department'] ?? widget.profile['department'] ?? appUserData['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์').toString();
    final String affiliationText = formatDepartmentAffiliation(pos, dept, fac);

    final String reason = titleCtrl.text.trim().isNotEmpty ? titleCtrl.text.trim() : '........................................';
    final String loc = locationCtrl.text.trim().isNotEmpty ? locationCtrl.text.trim() : '........................................';
    final String startStr = startDate != null ? formatThaiDate(startDate) : '....................';
    final String endStr = endDate != null ? formatThaiDate(endDate) : '....................';
    final String license = (transportType == 'รถยนต์ส่วนบุคคล' && licensePlateCtrl.text.trim().isNotEmpty)
        ? 'หมายเลขทะเบียน ${licensePlateCtrl.text.trim()}'
        : '';

    final double dist = double.tryParse(distanceCtrl.text.trim()) ?? 0;
    final double allowRate = double.tryParse(allowanceRateCtrl.text.trim()) ?? 0;
    final double roomRate = double.tryParse(roomRateCtrl.text.trim()) ?? 0;
    final int rooms = int.tryParse(roomCountCtrl.text.trim()) ?? 0;
    final int nights = int.tryParse(nightsCountCtrl.text.trim()) ?? 0;

    double sumAllowance = 0;
    double sumAccommodation = 0;
    double sumTransport = 0;
    double sumOther = 0;
    double grandTotal = 0;
    for (final t in travelers) {
      sumAllowance += double.tryParse((t['allowance'] ?? 0).toString()) ?? 0;
      sumAccommodation += double.tryParse((t['accommodation'] ?? 0).toString()) ?? 0;
      sumTransport += double.tryParse((t['transport'] ?? 0).toString()) ?? 0;
      sumOther += double.tryParse((t['other'] ?? 0).toString()) ?? 0;
      grandTotal += double.tryParse((t['total'] ?? 0).toString()) ?? 0;
    }

    final int travelerCount = travelers.length;
    final int dCount = calculatedDays > 0 ? calculatedDays : 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildA4PaperContainer(
          pageBadge: 'หน้าที่ 1 • บันทึกข้อความ CPRU-001 (A4)',
          child: DefaultTextStyle(
            style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Center(
                  child: Text('บันทึกข้อความ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
                ),
                const SizedBox(height: 6),
                RichText(
                  text: TextSpan(
                    style: const TextStyle(fontSize: 11.5, color: Colors.black87),
                    children: [
                      const TextSpan(text: 'ส่วนราชการ: ', style: TextStyle(fontWeight: FontWeight.bold)),
                      TextSpan(text: '$fac สำนักงานคณบดี โทร 0 4481 5111 ต่อ 4100'),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('ที่: อว ..................................................', style: TextStyle(fontSize: 11.5)),
                    Text('วันที่: $todayThai', style: const TextStyle(fontSize: 11.5)),
                  ],
                ),
                RichText(
                  text: TextSpan(
                    style: const TextStyle(fontSize: 11.5, color: Colors.black87, fontWeight: FontWeight.bold),
                    children: [
                      const TextSpan(text: 'เรื่อง: '),
                      TextSpan(
                        text: widget.isWithExpense
                            ? 'ขออนุมัติไปราชการโดยเบิกค่าใช้จ่าย'
                            : 'ขออนุญาตไปราชการโดยไม่เบิกค่าใช้จ่ายในการเดินทางไปราชการ',
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.black, thickness: 1, height: 14),
                const Text('เรียน  อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                const SizedBox(height: 4),
                const Text('สรุปเรื่อง', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                RichText(
                  textAlign: TextAlign.justify,
                  text: TextSpan(
                    style: const TextStyle(fontSize: 11.5, color: Colors.black87, height: 1.55),
                    children: [
                      const TextSpan(text: '          ด้วย'),
                      TextSpan(text: fac),
                      const TextSpan(text: ' มีความประสงค์จะขออนุญาตให้ '),
                      TextSpan(
                        text: travelerCount > 1 ? '$teacherName และคณะ รวม $travelerCount คน' : teacherName,
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B5E20)),
                      ),
                      TextSpan(text: ' $affiliationText เดินทางไปราชการ เพื่อ'),
                      TextSpan(text: reason, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                      const TextSpan(text: ' ระหว่างวันที่ '),
                      TextSpan(text: startStr, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                      const TextSpan(text: ' ถึงวันที่ '),
                      TextSpan(text: endStr, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                      const TextSpan(text: ' ณ '),
                      TextSpan(text: loc, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                      TextSpan(
                        text: widget.isWithExpense
                            ? ' โดยมีสิทธิเบิกค่าใช้จ่ายจาก$budgetType $fac ประจำปีงบประมาณ พ.ศ. $fiscalYear ตามประกาศมหาวิทยาลัยราชภัฏชัยภูมิ เรื่อง หลักเกณฑ์การเบิกค่าใช้จ่ายในการเดินทางไปราชการ พ.ศ. 2566'
                            : ' โดยไม่เบิกค่าใช้จ่ายในการเดินทางไปราชการ',
                      ),
                    ],
                  ),
                ),
                if (widget.isWithExpense) ...[
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(left: 16, right: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('ซึ่งจำนวนเงินที่ใช้ในการขอเบิกค่าใช้จ่ายในการเดินทางไปราชการ ดังนี้', style: TextStyle(fontSize: 11.5)),
                        const SizedBox(height: 2),
                        _buildLiveExpenseLine(
                          label: '1. ค่าเบี้ยเลี้ยงอาจารย์ ($travelerCount คน x ${allowRate.toStringAsFixed(0)} บาท x $dCount วัน)',
                          amount: sumAllowance.toStringAsFixed(0),
                        ),
                        _buildLiveExpenseLine(
                          label: '2. ค่าที่พัก (${roomRate.toStringAsFixed(0)} บาท x $rooms ห้อง x $nights คืน)',
                          amount: sumAccommodation.toStringAsFixed(0),
                        ),
                        _buildLiveExpenseLine(
                          label: '3. ค่าน้ำมันเชื้อเพลิง (${dist.toStringAsFixed(0)} กิโลเมตร x 4 บาท x 2 ไป-กลับ)',
                          amount: sumTransport.toStringAsFixed(0),
                        ),
                        if (sumOther > 0)
                          _buildLiveExpenseLine(
                            label: '4. ค่าใช้จ่ายอื่น ๆ',
                            amount: sumOther.toStringAsFixed(0),
                          ),
                        _buildLiveExpenseLine(
                          label: 'รวมทั้งสิ้น (-${formatThaiBaht(grandTotal)}-)',
                          amount: grandTotal.toStringAsFixed(0),
                          isBold: true,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                const Text('ข้อกฎหมาย/ข้อมูลประกอบการพิจารณา/เอกสารที่เกี่ยวข้อง', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (refDocs.isNotEmpty)
                        for (int i = 0; i < refDocs.length; i++)
                          Text('${i + 1}. ${refDocs[i]}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF1D4ED8)))
                      else
                        const Text('1. โครงการ/หนังสือสั่งการ/เอกสารที่เกี่ยวข้องในการไปราชการ', style: TextStyle(fontSize: 11)),
                      if (widget.isWithExpense)
                        Text('${refDocs.isEmpty ? 2 : refDocs.length + 1}. ประมาณการค่าใช้จ่าย และเอกสารที่เกี่ยวข้อง', style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                const Text('จึงเรียนมาเพื่อโปรดพิจารณา', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('1. อนุญาตให้${widget.isWithExpense ? "บุคลากร" : "อาจารย์"}เดินทางไปราชการ ระหว่างวันที่ $startStr ถึง $endStr', style: const TextStyle(fontSize: 11)),
                      Text('2. อนุญาตให้เดินทางด้วย $transportType $license', style: const TextStyle(fontSize: 11)),
                      if (widget.isWithExpense)
                        Text('3. อนุมัติให้เบิกจาก$budgetType ประจำปีงบประมาณ $fiscalYear จำนวน ${grandTotal.toStringAsFixed(0)} บาท', style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Column(
                    children: [
                      Text('(ลงชื่อ).................................................................', style: TextStyle(fontSize: 10.5)),
                      Text('(นางมาลินี วาสสามัคคี)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5)),
                      Text('เจ้าหน้าที่บริหารงานทั่วไป', style: TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(border: Border.all(color: Colors.black54, width: 0.7)),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ความเห็นผู้บังคับบัญชาตามสายงาน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5)),
                      Text('เรียน อธิการบดี', style: TextStyle(fontSize: 10)),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Column(
                          children: [
                            Text('(ผู้ช่วยศาสตราจารย์ ดร.สิริศักดิ์ อาจวิชัย)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10)),
                            Text('คณบดีคณะศิลปศาสตร์และวิทยาศาสตร์', style: TextStyle(fontSize: 9.5)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(border: Border.all(color: Colors.black54, width: 0.7)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('การพิจารณา/สั่งการ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5)),
                      Text('อนุญาตให้ไปราชการ ระหว่างวันที่ $startStr ถึง $endStr เดินทางด้วย $transportType $license', style: const TextStyle(fontSize: 10)),
                      if (widget.isWithExpense)
                        Text('อนุมัติให้เบิกจาก$budgetType ประจำปีงบประมาณ $fiscalYear จำนวน ${grandTotal.toStringAsFixed(0)} บาท', style: const TextStyle(fontSize: 10)),
                      const Align(
                        alignment: Alignment.centerRight,
                        child: Column(
                          children: [
                            Text('(ผู้ช่วยศาสตราจารย์ ดร.ฉัตรณรงค์ศักดิ์ สุธรรมดี)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10)),
                            Text('รองอธิการบดีฝ่ายวิชาการ ปฏิบัติราชการแทน อธิการบดี', style: TextStyle(fontSize: 9.5)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.isWithExpense) ...[
          const SizedBox(height: 14),
          _buildA4PaperContainer(
            pageBadge: 'หน้าที่ 2 • ตารางประมาณการค่าใช้จ่ายและแผนที่ (A4)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Text(
                    'ประมาณการค่าใช้จ่ายในการเดินทางไปราชการหน่วยงาน $fac\nวันที่ไปราชการ ระหว่างวันที่ $startStr ถึง $endStr',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                  ),
                ),
                const SizedBox(height: 8),
                Table(
                  border: TableBorder.all(color: Colors.black54, width: 0.7),
                  columnWidths: const {
                    0: FlexColumnWidth(0.6),
                    1: FlexColumnWidth(2.2),
                    2: FlexColumnWidth(0.8),
                    3: FlexColumnWidth(1.1),
                    4: FlexColumnWidth(1.1),
                    5: FlexColumnWidth(1.1),
                    6: FlexColumnWidth(0.8),
                    7: FlexColumnWidth(1.2),
                  },
                  children: [
                    TableRow(
                      decoration: BoxDecoration(color: Colors.grey.shade200),
                      children: const [
                        Padding(padding: EdgeInsets.all(4), child: Text('ที่', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: EdgeInsets.all(4), child: Text('ชื่อ-สกุล', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: EdgeInsets.all(4), child: Text('วัน', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: EdgeInsets.all(4), child: Text('เบี้ยเลี้ยง', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: EdgeInsets.all(4), child: Text('ที่พัก', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: EdgeInsets.all(4), child: Text('พาหนะ', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: EdgeInsets.all(4), child: Text('อื่น ๆ', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: EdgeInsets.all(4), child: Text('รวม', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                      ],
                    ),
                    for (int i = 0; i < travelers.length; i++)
                      TableRow(
                        children: [
                          Padding(padding: const EdgeInsets.all(4), child: Text('${i + 1}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5))),
                          Padding(padding: const EdgeInsets.all(4), child: Text((travelers[i]['name'] ?? '').toString(), style: const TextStyle(fontSize: 9.5))),
                          Padding(padding: const EdgeInsets.all(4), child: Text('$dCount', textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5))),
                          Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(travelers[i]['allowance']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5))),
                          Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(travelers[i]['accommodation']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5))),
                          Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(travelers[i]['transport']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5))),
                          Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(travelers[i]['other']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5))),
                          Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(travelers[i]['total']), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        ],
                      ),
                    TableRow(
                      decoration: BoxDecoration(color: Colors.green.shade50),
                      children: [
                        const SizedBox(),
                        const Padding(padding: EdgeInsets.all(4), child: Text('รวมทั้งสิ้น', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: const EdgeInsets.all(4), child: Text('$dCount', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(sumAllowance), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(sumAccommodation), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(sumTransport), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: const EdgeInsets.all(4), child: Text(formatPdfCell(sumOther), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5))),
                        Padding(padding: const EdgeInsets.all(4), child: Text(grandTotal.toStringAsFixed(0), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Color(0xFF15803D)))),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('ประมาณการระยะทาง (ให้คูณ 4 บาท/ก.ม.)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5)),
                const SizedBox(height: 6),
                if (mapImageBytes != null || mapImageUrl.isNotEmpty)
                  Container(
                    height: 150,
                    width: double.infinity,
                    decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade400)),
                    child: mapImageBytes != null
                        ? Image.memory(mapImageBytes!, fit: BoxFit.contain)
                        : Image.network(mapImageUrl, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Center(child: Text('แผนที่เส้นทางแนบแล้ว'))),
                  )
                else
                  Container(
                    height: 60,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300)),
                    child: const Text('(-ยังไม่มีภาพแผนที่ระยะทางแนบ-)', style: TextStyle(fontSize: 10.5, color: Colors.grey)),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // 📌 [ข้อที่ 3 แก้ไข] บังคับล็อกประเภทคำขอให้ตรงตาม widget.isWithExpense
  void _confirmAndSubmit() {
    if (!_formKey.currentState!.validate()) return;
    if (fullNameCtrl.text.trim().isEmpty) {
      showAppSnackBar(context, message: 'ไม่พบข้อมูลอาจารย์ผู้ยื่นคำขอ', isWarning: true);
      return;
    }
    if (startDate == null || endDate == null || calculatedDays <= 0) {
      showAppSnackBar(context, message: 'กรุณาเลือกช่วงเวลาการเดินทางที่ถูกต้อง', isWarning: true);
      return;
    }

    _recalculateTravelers();
    final targetId = widget.profile['employeeId'] ?? widget.profile['id'];
    final refDocs = _collectRefDocs();

    final double dist = double.tryParse(distanceCtrl.text.trim()) ?? 0;
    final double allowRate = double.tryParse(allowanceRateCtrl.text.trim()) ?? 0;
    final double roomRate = double.tryParse(roomRateCtrl.text.trim()) ?? 0;
    final int rooms = int.tryParse(roomCountCtrl.text.trim()) ?? 0;
    final int nights = int.tryParse(nightsCountCtrl.text.trim()) ?? 0;

    double sumAllowance = 0;
    double sumAccommodation = 0;
    double sumTransport = 0;
    double grandTotal = 0;
    for (final t in travelers) {
      sumAllowance += double.tryParse((t['allowance'] ?? 0).toString()) ?? 0;
      sumAccommodation += double.tryParse((t['accommodation'] ?? 0).toString()) ?? 0;
      sumTransport += double.tryParse((t['transport'] ?? 0).toString()) ?? 0;
      grandTotal += double.tryParse((t['total'] ?? 0).toString()) ?? 0;
    }

    final projectFundingName = hasProjectFunding ? projectFundingCtrl.text.trim() : '';
    final bool isWithExp = widget.isWithExpense;
    final String correctCategory = isWithExp ? 'ไปราชการ (เบิกค่าใช้จ่าย)' : 'ไปราชการ (ไม่เบิกค่าใช้จ่าย)';

    final expenseItems = isWithExp
        ? [
            {'travelers': travelers},
            {
              '__meta__': {
                'allowanceRate': allowRate,
                'allowanceTotal': sumAllowance,
                'roomRate': roomRate,
                'roomCount': rooms,
                'nightsCount': nights,
                'accommodationTotal': sumAccommodation,
                'fuelTotal': sumTransport,
                'distanceKm': dist,
                'department': widget.editingRequest?['department'] ?? widget.profile['department'] ?? appUserData['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์',
                'projectFundingName': projectFundingName,
                'totalExpense': grandTotal,
                'travelerCount': travelers.length,
                'otherExpenses': otherExpenseItems
                    .map((item) => {
                          'name': item['name']?.text.trim() ?? '',
                          'amount': item['amount']?.text.trim() ?? '',
                        })
                    .where((m) => m['name']!.isNotEmpty || m['amount']!.isNotEmpty)
                    .toList(),
              }
            }
          ]
        : [];

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(widget.editingRequest != null ? Icons.save_as_rounded : Icons.help_outline, color: const Color(0xFF1B5E20)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.editingRequest != null
                    ? 'ยืนยันการบันทึกข้อมูลที่แก้ไข'
                    : (isWithExp ? 'ยืนยันขอไปราชการ (เบิกค่าใช้จ่าย)' : 'ยืนยันขอไปราชการ (ไม่เบิกค่าใช้จ่าย)'),
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('ผู้เดินทาง: ${fullNameCtrl.text} ${travelers.length > 1 ? "และคณะ รวม ${travelers.length} คน" : ""}', style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('เรื่อง: ${titleCtrl.text}'),
              Text('สถานที่: ${locationCtrl.text}'),
              Text('ระยะเวลา: ${formatThaiDate(startDate)} ถึง ${formatThaiDate(endDate)} ($calculatedDays วัน)'),
              Text('ยานพาหนะ: $transportType${transportType == 'รถยนต์ส่วนบุคคล' && licensePlateCtrl.text.isNotEmpty ? ' (${licensePlateCtrl.text})' : ''}'),
              if (isWithExp) ...[
                if (projectFundingName.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('ของบจากโครงการ: $projectFundingName', style: const TextStyle(color: Colors.indigo, fontWeight: FontWeight.bold)),
                ],
                const SizedBox(height: 4),
                Text('งบประมาณที่ขอเบิก: ${grandTotal.toStringAsFixed(0)} บาท (${formatThaiBaht(grandTotal)})', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
              ],
              if (attachmentName.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('เอกสารแนบ: $attachmentName', style: const TextStyle(color: Colors.indigo, fontWeight: FontWeight.bold)),
              ],
              const Divider(height: 20),
              const Text(
                'เมื่อส่งแล้ว เอกสารจะถูกส่งตรงไปยัง:\n"เจ้าหน้าที่บริหารงานทั่วไป" เพื่อตรวจสอบ แก้ไขงบประมาณ และพิมพ์เอกสารเสนอตามลำดับขั้น',
                style: TextStyle(fontSize: 13, color: Colors.blueGrey),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white, elevation: 0),
            onPressed: () {
              Navigator.pop(ctx);
              widget.onSubmit({
                'id': widget.editingRequest != null ? widget.editingRequest!['id'] : DateTime.now().millisecondsSinceEpoch.toString(),
                'user_id': targetId,
                'fullName': fullNameCtrl.text.trim(),
                'faculty': facultyCtrl.text.trim(),
                'department': widget.editingRequest?['department'] ?? widget.profile['department'] ?? appUserData['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์',
                'position': getHighestPosition(positionCtrl.text.trim()),
                'isVacation': false,
                'isTrip': true,
                'category': correctCategory,
                'reason': titleCtrl.text.trim(),
                'location': locationCtrl.text.trim(),
                'start': formatThaiDate(startDate),
                'end': formatThaiDate(endDate),
                'days': '$calculatedDays',
                'transport': transportType,
                'licensePlate': transportType == 'รถยนต์ส่วนบุคคล' ? licensePlateCtrl.text.trim() : '',
                'expenseItems': isWithExp ? expenseItems : [],
                'totalExpense': isWithExp ? grandTotal : 0.0,
                'travelers': travelers,
                'currentStage': 0,
                'status': 'กำลังดำเนินการ',
                'signers': <String, dynamic>{},
                'isExpenseClaim': isWithExp,
                'is_expense_claim': isWithExp,
                'hasRelatedDept': true,
                'refDocumentTitle': refDocs.join(' | '),
                'refDocList': refDocs,
                'budgetSourceType': budgetType,
                'fiscalYear': fiscalYear,
                'projectFundingName': projectFundingName,
                'distanceKm': dist,
                'routeMapUrl': mapImageUrl,
                'attachmentUrl': attachmentUrl,
                'attachmentName': attachmentName,
              });
              Navigator.pop(context);
              if (widget.editingRequest == null) {
                showAppSnackBar(context, message: 'ส่งคำขอไปราชการเรียบร้อยแล้ว');
              }
            },
            child: Text(widget.editingRequest != null ? 'บันทึกข้อมูล' : 'ยืนยันส่งคำขอ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final bool isPrivateCar = transportType == 'รถยนต์ส่วนบุคคล';

    final int currentYear = today.year + 543;
    final List<String> fiscalYears = List.generate(7, (i) => '${currentYear - 2 + i}');
    if (!fiscalYears.contains(fiscalYear)) {
      fiscalYear = '$currentYear';
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: buildCustomFormAppBar(
        context: context,
        title: widget.isWithExpense ? 'ขออนุมัติไปราชการ (เบิกค่าใช้จ่าย)' : 'ขออนุมัติไปราชการ (ไม่เบิกค่าใช้จ่าย)',
        subtitle: 'บันทึกข้อความขออนุมัติเดินทางไปราชการ • แบบฟอร์ม CPRU-001',
        icon: widget.isWithExpense ? Icons.monetization_on_outlined : Icons.flight_takeoff_rounded,
        gradientColors: widget.isWithExpense ? const [Color(0xFF15803D), Color(0xFF22C55E)] : const [Color(0xFF1D4ED8), Color(0xFF3B82F6)],
        badgeText: 'แบบ CPRU-001',
      ),
      body: buildResponsiveSplitForm(
        formChild: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
                  SizedBox(
                    width: double.infinity,
                    child: Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey.shade200)),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    widget.isWithExpense ? 'บันทึกข้อความ ขออนุมัติไปราชการโดยเบิกค่าใช้จ่าย' : 'บันทึกข้อความ ขออนุญาตไปราชการโดยไม่เบิกค่าใช้จ่าย',
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(color: widget.isWithExpense ? Colors.green.shade50 : Colors.blue.shade50, borderRadius: BorderRadius.circular(8)),
                                  child: Text('วันที่: ${today.day} ${thaiMonths[today.month]} ${today.year + 543}', style: TextStyle(fontWeight: FontWeight.bold, color: widget.isWithExpense ? Colors.green.shade900 : Colors.blue.shade900, fontSize: 12)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text('ส่วนราชการ: คณะศิลปศาสตร์และวิทยาศาสตร์ สำนักงานคณบดี โทร 0 4481 5111 ต่อ 4100', style: TextStyle(color: Colors.grey, fontSize: 12.5)),
                            const Text('เรียน: อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ', style: TextStyle(color: Colors.grey, fontSize: 12.5)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  buildLeaveSectionCard(
                    title: '1. ข้อมูลอาจารย์ผู้ขออนุมัติเดินทางไปราชการ',
                    icon: Icons.person_outline_rounded,
                    color: Colors.blueGrey,
                    child: Column(
                      children: [
                        TextFormField(
                          controller: fullNameCtrl,
                          readOnly: true,
                          decoration: const InputDecoration(labelText: 'ข้าพเจ้า (ชื่อ-นามสกุล)', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F5F9), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: TextFormField(controller: positionCtrl, readOnly: true, decoration: const InputDecoration(labelText: 'ตำแหน่ง', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F5F9), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)))),
                            const SizedBox(width: 10),
                            Expanded(child: TextFormField(controller: facultyCtrl, readOnly: true, decoration: const InputDecoration(labelText: 'สังกัด', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F5F9), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  buildLeaveSectionCard(
                    title: '2. รายละเอียดการเดินทางไปราชการ',
                    icon: Icons.flight_takeoff,
                    color: Colors.indigo,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'เรื่อง / วัตถุประสงค์การไปราชการ (เพื่อ...) *',
                            hintText: 'เช่น เพื่อเข้าร่วมกิจกรรม "MIND WAY ครั้งที่ 2/69" หรือ เพื่อเข้าร่วมอบรม...',
                            border: OutlineInputBorder(),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          ),
                          validator: (val) => val == null || val.trim().isEmpty ? 'กรุณาระบุวัตถุประสงค์' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: locationCtrl,
                          decoration: const InputDecoration(
                            labelText: 'สถานที่ปฏิบัติราชการ (ณ สถานที่, อำเภอ, จังหวัด) *',
                            hintText: 'เช่น ณ Convention Hall 1 - 6 สถาบันการจัดการปัญญาภิวัฒน์ จังหวัดนนทบุรี',
                            border: OutlineInputBorder(),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          ),
                          validator: (val) => val == null || val.trim().isEmpty ? 'กรุณาระบุสถานที่' : null,
                        ),
                        const SizedBox(height: 14),
                        const Text('กำหนดการเดินทาง *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 8),

                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isNarrow = constraints.maxWidth < 500;
                            final startBtn = OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                              icon: const Icon(Icons.calendar_today, size: 16),
                              label: Text(startDate == null ? 'ตั้งแต่วันที่ *' : formatThaiDate(startDate), overflow: TextOverflow.ellipsis),
                              onPressed: () async {
                                final picked = await showDatePicker(context: context, initialDate: startDate ?? DateTime.now(), firstDate: DateTime(2025), lastDate: DateTime(2035));
                                if (picked != null) {
                                  setState(() {
                                    startDate = picked;
                                    calculatedDays = calculateDays(startDate, endDate);
                                    _recalculateTravelers();
                                  });
                                }
                              },
                            );

                            final endBtn = OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                              icon: const Icon(Icons.event, size: 16),
                              label: Text(endDate == null ? 'ถึงวันที่ *' : formatThaiDate(endDate), overflow: TextOverflow.ellipsis),
                              onPressed: () async {
                                final picked = await showDatePicker(context: context, initialDate: endDate ?? (startDate ?? DateTime.now()), firstDate: startDate ?? DateTime(2025), lastDate: DateTime(2035));
                                if (picked != null) {
                                  setState(() {
                                    endDate = picked;
                                    calculatedDays = calculateDays(startDate, endDate);
                                    _recalculateTravelers();
                                  });
                                }
                              },
                            );

                            final badgeBox = Container(
                              height: 48,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(color: Colors.blue.shade50, border: Border.all(color: Colors.blue.shade300), borderRadius: BorderRadius.circular(8)),
                              alignment: Alignment.center,
                              child: Text(calculatedDays > 0 ? 'รวม $calculatedDays วัน' : 'ยังไม่เลือกวัน', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue.shade900)),
                            );

                            if (isNarrow) {
                              return Column(
                                children: [
                                  Row(children: [Expanded(child: startBtn), const SizedBox(width: 8), Expanded(child: endBtn)]),
                                  const SizedBox(height: 8),
                                  SizedBox(width: double.infinity, child: badgeBox),
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(flex: 3, child: startBtn),
                                const SizedBox(width: 8),
                                Expanded(flex: 3, child: endBtn),
                                const SizedBox(width: 8),
                                Expanded(flex: 2, child: badgeBox),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  buildLeaveSectionCard(
                    title: '3. ยานพาหนะที่ใช้เดินทาง',
                    icon: Icons.directions_car,
                    color: Colors.teal,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              flex: isPrivateCar ? 3 : 6,
                              child: DropdownButtonFormField<String>(
                                value: transportType,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: 'ยานพาหนะ *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                                items: const ['รถยนต์ส่วนบุคคล', 'รถโดยสารประจำทาง', 'รถตู้มหาวิทยาลัย', 'เครื่องบิน'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => transportType = val);
                                },
                              ),
                            ),
                            if (isPrivateCar) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  controller: licensePlateCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'หมายเลขทะเบียนรถ *',
                                    hintText: 'เช่น กต 9133 ชัยภูมิ',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  ),
                                  validator: (val) => isPrivateCar && (val == null || val.trim().isEmpty) ? 'กรุณากรอกทะเบียนรถ' : null,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (widget.isWithExpense) ...[
                    buildLeaveSectionCard(
                      title: '4. ข้อมูลประมาณการค่าใช้จ่ายในการเดินทาง (เบิกงบประมาณ)',
                      icon: Icons.calculate_outlined,
                      color: const Color(0xFF15803D),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: DropdownButtonFormField<String>(
                                  value: budgetType,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'แหล่งงบประมาณ *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                                  items: const ['งบประมาณแผ่นดิน', 'งบประมาณรายได้'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                                  onChanged: (val) {
                                    if (val != null) setState(() => budgetType = val);
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: DropdownButtonFormField<String>(
                                  value: fiscalYear,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'ปีงบประมาณ พ.ศ. *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                                  items: fiscalYears.map((y) => DropdownMenuItem(value: y, child: Text(y))).toList(),
                                  onChanged: (val) {
                                    if (val != null) setState(() => fiscalYear = val);
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: hasProjectFunding ? Colors.blue.shade50.withValues(alpha: 0.6) : Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: hasProjectFunding ? Colors.blue.shade300 : Colors.grey.shade300),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('ของบสนับสนุนจากโครงการ (ถ้ามี)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  subtitle: const Text('ติ๊กเลือกเพื่อระบุชื่อโครงการสำหรับเสนอให้เจ้าหน้าที่ตรวจสอบ (จะไม่ปรากฏในเอกสาร PDF ทางราชการ)', style: TextStyle(fontSize: 11.5, color: Colors.grey)),
                                  value: hasProjectFunding,
                                  activeColor: const Color(0xFF1B5E20),
                                  onChanged: (val) {
                                    setState(() {
                                      hasProjectFunding = val ?? false;
                                      if (!hasProjectFunding) projectFundingCtrl.clear();
                                    });
                                  },
                                ),
                                if (hasProjectFunding) ...[
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: projectFundingCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'ระบุชื่อโครงการที่ขอรับการสนับสนุนงบประมาณ *',
                                      hintText: 'เช่น โครงการส่งเสริมและพัฒนาทักษะวิชาการ ประจำปีงบประมาณ...',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      filled: true,
                                      fillColor: Colors.white,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: distanceCtrl,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                                  decoration: const InputDecoration(
                                    labelText: 'ระยะทางเที่ยวเดียว (กม.) *',
                                    hintText: 'เช่น 331',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  onChanged: (_) => setState(() => _recalculateTravelers()),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextFormField(
                                  controller: allowanceRateCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: const InputDecoration(
                                    labelText: 'เบี้ยเลี้ยง/วัน (บาท) *',
                                    hintText: 'เช่น 240',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  onChanged: (_) => setState(() => _recalculateTravelers()),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  controller: roomRateCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: const InputDecoration(
                                    labelText: 'ค่าที่พัก/คืน (บาท) *',
                                    hintText: 'เช่น 1400',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  onChanged: (_) => setState(() => _recalculateTravelers()),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  controller: roomCountCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: const InputDecoration(
                                    labelText: 'จำนวนห้อง',
                                    hintText: 'เช่น 1',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  onChanged: (_) => setState(() => _recalculateTravelers()),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  controller: nightsCountCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: const InputDecoration(
                                    labelText: 'จำนวนคืน',
                                    hintText: 'เช่น 1',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  onChanged: (_) => setState(() => _recalculateTravelers()),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Row(
                                      children: [
                                        Icon(Icons.playlist_add_rounded, color: Color(0xFF0F766E), size: 20),
                                        SizedBox(width: 6),
                                        Text('ค่าใช้จ่ายอื่น ๆ (ถ้ามี)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F766E))),
                                      ],
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF0F766E),
                                        side: const BorderSide(color: Color(0xFF0F766E)),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      ),
                                      icon: const Icon(Icons.add, size: 16),
                                      label: const Text('เพิ่มรายการค่าใช้จ่ายอื่น ๆ', style: TextStyle(fontSize: 12)),
                                      onPressed: _addOtherExpenseRow,
                                    ),
                                  ],
                                ),
                                if (otherExpenseItems.isEmpty) ...[
                                  const SizedBox(height: 6),
                                  const Text('ยังไม่มีรายการค่าใช้จ่ายอื่น ๆ (หากมีค่าลงทะเบียน หรือค่าผ่านทาง ให้กดปุ่มเพิ่มรายการด้านบน)', style: TextStyle(color: Colors.grey, fontSize: 11.5)),
                                ] else ...[
                                  const SizedBox(height: 10),
                                  for (int i = 0; i < otherExpenseItems.length; i++)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            flex: 3,
                                            child: TextFormField(
                                              controller: otherExpenseItems[i]['name'],
                                              decoration: InputDecoration(
                                                labelText: 'ชื่อรายการที่ ${i + 1}',
                                                hintText: 'เช่น ค่าลงทะเบียน, ค่าผ่านทาง',
                                                border: const OutlineInputBorder(),
                                                isDense: true,
                                                filled: true,
                                                fillColor: Colors.white,
                                              ),
                                              onChanged: (_) => setState(() => _recalculateTravelers()),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            flex: 2,
                                            child: TextFormField(
                                              controller: otherExpenseItems[i]['amount'],
                                              keyboardType: TextInputType.number,
                                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                              decoration: const InputDecoration(
                                                labelText: 'จำนวนเงิน (บาท)',
                                                hintText: 'เช่น 500',
                                                border: OutlineInputBorder(),
                                                isDense: true,
                                                filled: true,
                                                fillColor: Colors.white,
                                              ),
                                              onChanged: (_) => setState(() => _recalculateTravelers()),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          IconButton(
                                            icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                            tooltip: 'ลบรายการนี้',
                                            onPressed: () => _removeOtherExpenseRow(i),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Divider(height: 1),
                          const SizedBox(height: 14),

                          _buildTravelersAndSummarySection(),
                          const SizedBox(height: 16),

                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.blue.shade200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.map_rounded, color: Colors.indigo, size: 20),
                                    SizedBox(width: 8),
                                    Text('ภาพแผนที่ระยะทาง Google Maps (แสดงในหน้าที่ 2 ของ PDF):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.indigo)),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                if (mapImageBytes != null || mapImageUrl.isNotEmpty) ...[
                                  Container(
                                    height: 160,
                                    width: double.infinity,
                                    decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade400), borderRadius: BorderRadius.circular(8), color: Colors.white),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: mapImageBytes != null
                                          ? Image.memory(mapImageBytes!, fit: BoxFit.contain)
                                          : Image.network(
                                              mapImageUrl,
                                              fit: BoxFit.contain,
                                              errorBuilder: (ctx, err, stack) => const Center(child: Text('ไม่สามารถโหลดตัวอย่างรูปแผนที่ได้ กดปุ่มเปิดดูด้านล่าง', style: TextStyle(fontSize: 12, color: Colors.grey))),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo, foregroundColor: Colors.white),
                                      icon: isUploadingMap
                                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                          : Icon((mapImageBytes != null || mapImageUrl.isNotEmpty) ? Icons.change_circle_outlined : Icons.add_photo_alternate_outlined, size: 16),
                                      label: Text(isUploadingMap ? 'กำลังอัปโหลด...' : ((mapImageBytes != null || mapImageUrl.isNotEmpty) ? 'เปลี่ยน/แนบทับรูปภาพแผนที่' : 'เลือกรูปภาพแผนที่ระยะทาง (Google Maps)')),
                                      onPressed: isUploadingMap ? null : _pickAndUploadMap,
                                    ),
                                    if (mapImageUrl.isNotEmpty)
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.open_in_new, size: 15),
                                        label: const Text('เปิดดูรูปแผนที่เต็ม'),
                                        onPressed: () async {
                                          await launchUrl(Uri.parse(mapImageUrl), mode: LaunchMode.externalApplication);
                                        },
                                      ),
                                    if (mapImageBytes != null || mapImageUrl.isNotEmpty)
                                      TextButton.icon(
                                        icon: const Icon(Icons.delete_outline, color: Colors.red, size: 16),
                                        onPressed: () => setState(() {
                                          mapImageBytes = null;
                                          mapImageUrl = '';
                                        }),
                                        label: const Text('ลบรูปภาพ', style: TextStyle(color: Colors.red)),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  buildLeaveSectionCard(
                    title: widget.isWithExpense ? '5. แนบหนังสือเชิญ / เอกสารโครงการประกอบ' : '4. แนบหนังสือเชิญ / โปสเตอร์ประชาสัมพันธ์ประกอบ',
                    icon: Icons.attach_file_rounded,
                    color: Colors.deepOrange,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('แนบไฟล์หนังสือเชิญ, หนังสือสั่งการ หรือโครงการ/โปสเตอร์ประชาสัมพันธ์ (รองรับ PDF, JPG, PNG):', style: TextStyle(fontSize: 12.5, color: Colors.grey)),
                        const SizedBox(height: 10),
                        if (attachmentName.isNotEmpty || attachmentUrl.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(color: Colors.orange.shade50.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.orange.shade300)),
                            child: Row(
                              children: [
                                const Icon(Icons.description, color: Colors.deepOrange, size: 22),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(attachmentName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)), overflow: TextOverflow.ellipsis),
                                      const Text('อัปโหลดเอกสารต้นเรื่องเรียบร้อยแล้ว', style: TextStyle(fontSize: 11, color: Colors.green)),
                                    ],
                                  ),
                                ),
                                if (attachmentUrl.isNotEmpty)
                                  IconButton(
                                    icon: const Icon(Icons.open_in_new, color: Colors.deepOrange, size: 20),
                                    tooltip: 'เปิดดูเอกสาร',
                                    onPressed: () async {
                                      await launchUrl(Uri.parse(attachmentUrl), mode: LaunchMode.externalApplication);
                                    },
                                  ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                  tooltip: 'ลบไฟล์',
                                  onPressed: () {
                                    setState(() {
                                      attachmentUrl = '';
                                      attachmentName = '';
                                      attachmentBytes = null;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: attachmentName.isNotEmpty ? Colors.grey.shade100 : Colors.deepOrange.shade50,
                            foregroundColor: attachmentName.isNotEmpty ? Colors.black87 : Colors.deepOrange.shade900,
                            elevation: 0,
                            side: BorderSide(color: attachmentName.isNotEmpty ? Colors.grey.shade300 : Colors.deepOrange.shade300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          icon: isUploadingAttachment
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.deepOrange))
                              : Icon(attachmentName.isNotEmpty ? Icons.change_circle_outlined : Icons.upload_file, size: 18),
                          label: Text(isUploadingAttachment ? 'กำลังอัปโหลด...' : (attachmentName.isNotEmpty ? 'เปลี่ยนเอกสารโครงการ' : 'เลือกไฟล์หนังสือเชิญ / โครงการประกอบ')),
                          onPressed: isUploadingAttachment ? null : _pickAndUploadAttachment,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  buildLeaveSectionCard(
                    title: widget.isWithExpense ? '6. ข้อกฎหมาย / เอกสารที่เกี่ยวข้อง' : '5. ข้อกฎหมาย / เอกสารที่เกี่ยวข้อง',
                    icon: Icons.menu_book_rounded,
                    color: Colors.blueGrey.shade800,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('ระบุรายการเอกสารอ้างอิงหรือหนังสือเชิญ (พิมพ์เนื้อหาแต่ละข้อ เช่น หนังสือเชิญ หรือโครงการ/โปสเตอร์):', style: TextStyle(fontSize: 12, color: Colors.grey)),
                        const SizedBox(height: 10),
                        for (int i = 0; i < refDocControllers.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                CircleAvatar(radius: 12, backgroundColor: Colors.blueGrey.shade100, child: Text('${i + 1}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey.shade900))),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    controller: refDocControllers[i],
                                    decoration: InputDecoration(
                                      labelText: 'ข้อที่ ${i + 1}',
                                      hintText: i == 0
                                          ? 'เช่น หนังสือเชิญ ที่ สปร. ... เรื่อง ...'
                                          : (i == 1 ? 'เช่น ประมาณการค่าใช้จ่าย และเอกสารที่เกี่ยวข้อง' : 'เอกสาร/โครงการที่เกี่ยวข้อง...'),
                                      border: const OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                    ),
                                  ),
                                ),
                                if (refDocControllers.length > 1)
                                  IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20), onPressed: () => _removeRefDocRow(i)),
                              ],
                            ),
                          ),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF1B5E20)),
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('เพิ่มข้อเอกสารที่เกี่ยวข้อง', style: TextStyle(fontSize: 12.5)),
                          onPressed: _addRefDocRow,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.isWithExpense ? const Color(0xFF15803D) : const Color(0xFF1D4ED8),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      minimumSize: const Size(double.infinity, 50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: Icon(widget.editingRequest != null ? Icons.save_rounded : Icons.send_rounded, size: 18),
                    label: Text(
                      widget.editingRequest != null
                          ? 'บันทึกข้อมูล'
                          : (widget.isWithExpense ? 'ส่งคำขอไปราชการ (เบิกค่าใช้จ่าย)' : 'ส่งคำขอไปราชการ (ไม่เบิกค่าใช้จ่าย)'),
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                    ),
                    onPressed: _confirmAndSubmit,
                  ),
                  const SizedBox(height: 26),
                ],
              ),
            ),
        previewChild: _buildLiveTripPreview(),
      ),
    );
  }
}
