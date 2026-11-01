import 'dart:typed_data';
import 'package:flutter/material.dart' hide CrossAxisAlignment;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'global_state.dart';

// ====================================================
// ค่าคงที่และตัวแปลงตัวเลข/วันที่ภาษาไทย (เลขอารบิกทั้งหมด)
// ====================================================
const List<String> thaiMonths = [
  '', 'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
  'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม'
];

String formatPdfCell(dynamic val) {
  if (val == null) return '-';
  final s = val.toString().trim();
  if (s.isEmpty || s == '0' || s == '-' || s == '๐') return '-';
  final n = num.tryParse(s);
  if (n != null && n == 0) return '-';
  return s;
}

String formatThaiBaht(num? amount) {
  if (amount == null || amount == 0) return '(-ศูนย์บาทถ้วน-)';

  final thaiNums = ['', 'หนึ่ง', 'สอง', 'สาม', 'สี่', 'ห้า', 'หก', 'เจ็ด', 'แปด', 'เก้า'];
  final thaiUnits = ['', 'สิบ', 'ร้อย', 'พัน', 'หมื่น', 'แสน', 'ล้าน'];

  int intVal = amount.toInt();
  if (intVal == 0) return '(-ศูนย์บาทถ้วน-)';

  String text = '';
  String numStr = intVal.toString();
  int len = numStr.length;

  for (int i = 0; i < len; i++) {
    int digit = int.parse(numStr[i]);
    int unitIdx = len - i - 1;

    if (digit != 0) {
      if (unitIdx % 6 == 1 && digit == 1) {
        text += 'สิบ';
      } else if (unitIdx % 6 == 1 && digit == 2) {
        text += 'ยี่สิบ';
      } else if (unitIdx % 6 == 0 && digit == 1 && i > 0 && numStr[i - 1] != '0') {
        text += 'เอ็ด';
      } else {
        text += thaiNums[digit] + thaiUnits[unitIdx % 6];
      }
    }
    if (unitIdx > 0 && unitIdx % 6 == 0) {
      text += 'ล้าน';
    }
  }

  return '(-$textบาทถ้วน-)';
}

// ====================================================
// หน้าจอสำหรับดูตัวอย่างและพิมพ์เอกสาร PDF (PdfViewScreen)
// ====================================================
class PdfViewScreen extends StatelessWidget {
  final String title;
  final Future<Uint8List> Function(PdfPageFormat) builder;

  const PdfViewScreen({super.key, required this.title, required this.builder});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
      ),
      body: PdfPreview(
        build: builder,
        allowPrinting: true,
        allowSharing: true,
        canChangePageFormat: false,
        initialPageFormat: PdfPageFormat.a4,
        pdfFileName: '$title.pdf',
      ),
    );
  }
}

// ====================================================
// 1. PDF: บันทึกข้อความไปราชการ CPRU-001 (แบบเบิกค่าใช้จ่าย)
// ====================================================
Future<Uint8List> buildTripWithExpensePdf({
  required PdfPageFormat format,
  required Map<String, dynamic> profile,
  required String category,
  required String reason,
  required String start,
  required String end,
  required Map<String, dynamic> stats,
  required Map<dynamic, dynamic> signers,
  Map<String, dynamic>? tripData,
  Uint8List? mapImageBytes,
  Uint8List? attachmentBytes,
  String? attachmentUrl,
}) async {
  final pdf = pw.Document();
  final font = await PdfGoogleFonts.sarabunRegular();
  final fontBold = await PdfGoogleFonts.sarabunBold();

  final teacherName = (tripData?['fullName'] ?? tripData?['full_name'] ?? '').toString().trim().isNotEmpty
      ? (tripData?['fullName'] ?? tripData?['full_name']).toString().trim()
      : '${profile['title'] ?? ''} ${profile['firstName'] ?? ''} ${profile['lastName'] ?? ''}'.trim();
  final position = getHighestPosition(tripData?['position'] ?? profile['position'] ?? 'อาจารย์', profile['positions']);
  final faculty = (tripData?['faculty'] ?? profile['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์').toString();
  String department = (tripData?['department'] ?? profile['department'] ?? '').toString().trim();
  if (department.isEmpty && tripData?['expenseItems'] is List) {
    for (final it in (tripData!['expenseItems'] as List)) {
      if (it is Map && it['__meta__'] is Map) {
        department = (it['__meta__']['department'] ?? '').toString().trim();
      }
    }
  }

  final String affiliationText = formatDepartmentAffiliation(position, department, faculty);

  final proposerName = (tripData?['proposerName'] ?? 'นางมาลินี วาสสามัคคี').toString();
  final tripLocation = (tripData?['location'] ?? '').toString();
  final transport = (tripData?['transport'] ?? 'รถยนต์ส่วนบุคคล').toString();
  final license = (tripData?['licensePlate'] ?? tripData?['license_plate'] ?? '').toString().trim();

  final List<dynamic> refDocsRaw = (tripData?['refDocList'] as List?) ?? [];
  final List<String> refDocs = refDocsRaw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();

  final budgetType = (tripData?['budgetSourceType'] ?? tripData?['budget_source_type'] ?? 'งบประมาณแผ่นดิน').toString();
  final fiscalYear = (tripData?['fiscalYear'] ?? tripData?['fiscal_year'] ?? '${DateTime.now().year + 544}').toString().trim();

  final double distKm = double.tryParse((tripData?['distanceKm'] ?? tripData?['distance_km'] ?? 0).toString()) ?? 0;
  final int daysCount = int.tryParse((tripData?['days'] ?? '1').toString()) ?? 1;

  double allowanceRate = double.tryParse((tripData?['allowanceRate'] ?? tripData?['allowance_rate'] ?? 240).toString()) ?? 240;
  double roomRate = double.tryParse((tripData?['roomRate'] ?? tripData?['room_rate'] ?? 1400).toString()) ?? 1400;
  int roomCount = int.tryParse((tripData?['roomCount'] ?? tripData?['room_count'] ?? 1).toString()) ?? 1;
  int nightsCount = int.tryParse((tripData?['nightsCount'] ?? tripData?['nights_count'] ?? 1).toString()) ?? 1;

  List<Map<String, dynamic>> travelers = [];
  if (tripData?['travelers'] is List && (tripData?['travelers'] as List).isNotEmpty) {
    travelers = List<Map<String, dynamic>>.from(tripData!['travelers']);
  } else {
    final defaultAllowance = allowanceRate * daysCount;
    final defaultRoom = roomRate * roomCount * nightsCount;
    final defaultFuel = distKm * 4 * 2;
    travelers = [
      {
        'name': teacherName,
        'days': daysCount,
        'allowance': defaultAllowance,
        'accommodation': defaultRoom,
        'transport': defaultFuel,
        'other': 0.0,
        'total': defaultAllowance + defaultRoom + defaultFuel,
      }
    ];
  }

  final int travelerCount = travelers.length;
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

  if (grandTotal == 0) {
    grandTotal = sumAllowance + sumAccommodation + sumTransport + sumOther;
  }
  final String totalText = formatThaiBaht(grandTotal);

  final bool hasRelatedDept = tripData?['hasRelatedDept'] == true || tripData?['has_related_dept'] == true;
  final String mapUrl = (tripData?['routeMapUrl'] ?? tripData?['route_map_url'] ?? '').toString().trim();

  pw.ImageProvider? mapNetImage;
  if (mapImageBytes != null && mapImageBytes.isNotEmpty) {
    mapNetImage = pw.MemoryImage(mapImageBytes);
  } else if (mapUrl.isNotEmpty) {
    try {
      mapNetImage = await networkImage(mapUrl);
    } catch (_) {}
  }

  String attachUrl = (attachmentUrl ?? tripData?['attachmentUrl'] ?? tripData?['attachment_url'] ?? '').toString().trim();
  if (attachUrl.isEmpty && signers['attachment'] != null && signers['attachment'] is Map) {
    attachUrl = (signers['attachment']['url'] ?? '').toString().trim();
  }

  pw.ImageProvider? attachNetImage;
  if (attachmentBytes != null && attachmentBytes.isNotEmpty) {
    attachNetImage = pw.MemoryImage(attachmentBytes);
  } else if (attachUrl.isNotEmpty) {
    final lower = attachUrl.toLowerCase();
    if (lower.contains('.jpg') || lower.contains('.jpeg') || lower.contains('.png') || lower.contains('.webp')) {
      try {
        attachNetImage = await networkImage(attachUrl);
      } catch (_) {}
    }
  }

  final today = DateTime.now();
  final todayThai = '${today.day} ${thaiMonths[today.month]} ${today.year + 543}';

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 45, vertical: 32),
      theme: pw.ThemeData.withFont(base: font, bold: fontBold),
      build: (pw.Context context) {
        return [
          pw.Center(child: pw.Text('บันทึกข้อความ', style: pw.TextStyle(font: fontBold, fontSize: 24))),
          pw.SizedBox(height: 6),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('ส่วนราชการ: ', style: pw.TextStyle(font: fontBold, fontSize: 13)),
            pw.Expanded(child: pw.Text('$faculty สำนักงานคณบดี โทร 0 4481 5111 ต่อ 4100', style: const pw.TextStyle(fontSize: 13))),
          ]),
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Row(children: [pw.Text('ที่: ', style: pw.TextStyle(font: fontBold, fontSize: 13)), pw.Text('อว ..................................................', style: const pw.TextStyle(fontSize: 13))]),
            pw.Row(children: [pw.Text('วันที่: ', style: pw.TextStyle(font: fontBold, fontSize: 13)), pw.Text(todayThai, style: const pw.TextStyle(fontSize: 13))]),
          ]),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('เรื่อง: ', style: pw.TextStyle(font: fontBold, fontSize: 13)),
            pw.Expanded(child: pw.Text('ขออนุมัติไปราชการโดยเบิกค่าใช้จ่าย', style: pw.TextStyle(font: fontBold, fontSize: 13))),
          ]),
          pw.Divider(thickness: 1.2, color: PdfColors.black),
          pw.SizedBox(height: 4),

          pw.Row(children: [
            pw.Text('เรียน  ', style: pw.TextStyle(font: fontBold, fontSize: 13)),
            pw.Text('อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ', style: const pw.TextStyle(fontSize: 13)),
          ]),
          pw.SizedBox(height: 4),

          pw.Text('สรุปเรื่อง', style: pw.TextStyle(font: fontBold, fontSize: 13)),
          pw.RichText(
            textAlign: pw.TextAlign.justify,
            text: pw.TextSpan(
              style: const pw.TextStyle(fontSize: 12.5, lineSpacing: 3),
              children: [
                const pw.TextSpan(text: '          ด้วย'),
                pw.TextSpan(text: faculty),
                const pw.TextSpan(text: ' มีความประสงค์จะขออนุญาตให้ '),
                pw.TextSpan(
                  text: travelerCount > 1 ? '$teacherName และคณะ รวม $travelerCount คน' : teacherName,
                  style: pw.TextStyle(font: fontBold),
                ),
                pw.TextSpan(text: ' $affiliationText'),
                const pw.TextSpan(text: ' เดินทางไปราชการ เพื่อ'),
                pw.TextSpan(text: reason.isEmpty ? '-' : reason),
                const pw.TextSpan(text: ' ระหว่างวันที่ '),
                pw.TextSpan(text: start.isEmpty ? '-' : start),
                const pw.TextSpan(text: ' ถึง '),
                pw.TextSpan(text: end.isEmpty ? '-' : end),
                const pw.TextSpan(text: ' ณ '),
                pw.TextSpan(text: tripLocation.isEmpty ? '-' : tripLocation),
                pw.TextSpan(text: ' โดยมีสิทธิเบิกค่าใช้จ่ายจาก$budgetType $faculty ${fiscalYear.isNotEmpty ? "ประจำปีงบประมาณ พ.ศ. $fiscalYear" : ""} ตามประกาศมหาวิทยาลัยราชภัฏชัยภูมิ เรื่อง หลักเกณฑ์การเบิกค่าใช้จ่ายในการเดินทางไปราชการ พ.ศ. 2566'),
              ],
            ),
          ),
          pw.SizedBox(height: 4),

          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 30, right: 10),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('ซึ่งจำนวนเงินที่ใช้ในการขอเบิกค่าใช้จ่ายในการเดินทางไปราชการ ดังนี้', style: const pw.TextStyle(fontSize: 12.5)),
                pw.SizedBox(height: 2),
                _buildPdfExpenseLine(
                  label: '1. ค่าเบี้ยเลี้ยงอาจารย์ ($travelerCount คน x ${allowanceRate.toStringAsFixed(0)} บาท x $daysCount วัน)',
                  amount: sumAllowance.toStringAsFixed(0),
                  font: font,
                ),
                _buildPdfExpenseLine(
                  label: '2. ค่าที่พัก (${roomRate.toStringAsFixed(0)} บาท x $roomCount ห้อง x $nightsCount คืน)',
                  amount: sumAccommodation.toStringAsFixed(0),
                  font: font,
                ),
                _buildPdfExpenseLine(
                  label: '3. ค่าน้ำมันเชื้อเพลิง (${distKm.toStringAsFixed(0)} กิโลเมตร x 4 บาท x 2 ไป-กลับ)',
                  amount: sumTransport.toStringAsFixed(0),
                  font: font,
                ),
                if (sumOther > 0)
                  _buildPdfExpenseLine(
                    label: '4. ค่าใช้จ่ายอื่น ๆ',
                    amount: sumOther.toStringAsFixed(0),
                    font: font,
                  ),
                _buildPdfExpenseLine(
                  label: 'รวมทั้งสิ้น $totalText',
                  amount: grandTotal.toStringAsFixed(0),
                  font: fontBold,
                  isBold: true,
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 6),

          pw.Text('ข้อกฎหมาย/ข้อมูลประกอบการพิจารณา/เอกสารที่เกี่ยวข้อง', style: pw.TextStyle(font: fontBold, fontSize: 13)),
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 20),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (refDocs.isNotEmpty)
                  for (int i = 0; i < refDocs.length; i++)
                    pw.Text('${i + 1}. ${refDocs[i]}', style: const pw.TextStyle(fontSize: 12))
                else
                  pw.Text('1. หนังสือ CP All ที่ สปร. 2915/2569 ลงวันที่ 3 กันยายน 2569 เรื่อง ขอเรียนเชิญกิจกรรม "MIND WAY ครั้งที่ 2/69"', style: const pw.TextStyle(fontSize: 12)),
                pw.Text('${refDocs.isEmpty ? 2 : refDocs.length + 1}. ประมาณการค่าใช้จ่าย และเอกสารที่เกี่ยวข้อง', style: const pw.TextStyle(fontSize: 12)),
              ],
            ),
          ),
          pw.SizedBox(height: 6),

          pw.Text('จึงเรียนมาเพื่อโปรดพิจารณา', style: pw.TextStyle(font: fontBold, fontSize: 13)),
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 20),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('1. อนุญาตให้บุคลากรเดินทางไปราชการ ระหว่างวันที่ ${start.isEmpty ? "-" : start} ถึง ${end.isEmpty ? "-" : end}', style: const pw.TextStyle(fontSize: 12)),
                pw.Text('2. อนุญาตให้เดินทางด้วย $transport ${license.isEmpty ? "" : "หมายเลขทะเบียน $license"}', style: const pw.TextStyle(fontSize: 12)),
                pw.Text('3. อนุมัติให้เบิกจาก$budgetType ${fiscalYear.isNotEmpty ? "ประจำปีงบประมาณ $fiscalYear" : ""} จำนวน ${grandTotal.toStringAsFixed(0)} บาท', style: const pw.TextStyle(fontSize: 12)),
              ],
            ),
          ),
          pw.SizedBox(height: 10),

          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text('(ลงชื่อ).................................................................', style: const pw.TextStyle(fontSize: 12)),
                pw.SizedBox(height: 2),
                pw.Text('($proposerName)', style: pw.TextStyle(font: fontBold, fontSize: 12)),
                pw.Text('เจ้าหน้าที่บริหารงานทั่วไป', style: const pw.TextStyle(fontSize: 11.5)),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          pw.Text('(ต่อ)', style: pw.TextStyle(font: fontBold, fontSize: 12)),
          pw.SizedBox(height: 4),

          pw.Container(
            padding: const pw.EdgeInsets.all(6),
            decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.8)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('ความเห็นผู้บังคับบัญชาตามสายงาน', style: pw.TextStyle(font: fontBold, fontSize: 11.5)),
                pw.Text('เรียน อธิการบดี', style: const pw.TextStyle(fontSize: 11)),
                pw.Text('.....................................................................................', style: const pw.TextStyle(fontSize: 10)),
                pw.Text('อื่นๆ.............................................................................', style: const pw.TextStyle(fontSize: 10)),
                pw.SizedBox(height: 8),
                pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text('(ลงชื่อ).......................................................', style: const pw.TextStyle(fontSize: 11)),
                      pw.Text('(ผู้ช่วยศาสตราจารย์ ดร.สิริศักดิ์  อาจวิชัย)', style: pw.TextStyle(font: fontBold, fontSize: 11)),
                      pw.Text('คณบดีคณะศิลปศาสตร์และวิทยาศาสตร์', style: const pw.TextStyle(fontSize: 10.5)),
                      pw.Text('วดป............................................................', style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 6),

          if (hasRelatedDept) ...[
            pw.Container(
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.8)),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('ความเห็นหน่วยงานที่เกี่ยวข้อง (ถ้ามี)', style: pw.TextStyle(font: fontBold, fontSize: 11.5)),
                  pw.Text('เรียน อธิการบดี', style: const pw.TextStyle(fontSize: 11)),
                  pw.Text('เห็นควรเบิกจ่ายจากงบประมาณ  (  /  ) แผ่นดิน   (     ) รายได้', style: const pw.TextStyle(fontSize: 10.5)),
                  pw.Text('แผนงาน/โครงการ $budgetType $faculty ${fiscalYear.isNotEmpty ? "ประจำปีงบประมาณ $fiscalYear" : ""}', style: const pw.TextStyle(fontSize: 10)),
                  pw.Text('งบประมาณทั้งสิ้น..................................ใช้ไปแล้ว...................................คงเหลือ.................................ใช้ครั้งนี้จำนวน ${grandTotal.toStringAsFixed(0)} บาท', style: const pw.TextStyle(fontSize: 10)),
                  pw.Text('อื่นๆ...............................................................................................................................................................................................', style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 6),
                  pw.Align(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        pw.Text('(ลงชื่อ)....................................................', style: const pw.TextStyle(fontSize: 10.5)),
                        pw.Text('(นางสาวนุชนาถ สุวรรณามังกร)', style: pw.TextStyle(font: fontBold, fontSize: 10.5)),
                        pw.Text('เจ้าหน้าที่บริหารงานทั่วไป', style: const pw.TextStyle(fontSize: 10)),
                        pw.Text('วดป............................................................', style: const pw.TextStyle(fontSize: 9.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 6),
          ],

          pw.Container(
            padding: const pw.EdgeInsets.all(6),
            decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.8)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('การพิจารณา/สั่งการ', style: pw.TextStyle(font: fontBold, fontSize: 11.5)),
                pw.Text('อนุญาตให้บุคลากรไปราชการ ระหว่างวันที่ ${start.isEmpty ? "-" : start} ถึง ${end.isEmpty ? "-" : end}', style: const pw.TextStyle(fontSize: 10.5)),
                pw.Text('อนุญาตให้เดินทางด้วย $transport ${license.isEmpty ? "" : "หมายเลขทะเบียน $license"}', style: const pw.TextStyle(fontSize: 10.5)),
                pw.Text('อนุมัติให้เบิกจาก$budgetType ${fiscalYear.isNotEmpty ? "ประจำปีงบประมาณ $fiscalYear" : ""} จำนวน ${grandTotal.toStringAsFixed(0)} บาท', style: const pw.TextStyle(fontSize: 10.5)),
                pw.Text('ให้สรุปรายงานการเดินทางไปราชการภายหลังจากเดินทางกลับทันที', style: const pw.TextStyle(fontSize: 10.5)),
                pw.Text('อื่นๆ........................................................................................................................................', style: const pw.TextStyle(fontSize: 10)),
                pw.SizedBox(height: 8),
                pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text('(ลงชื่อ).......................................................', style: const pw.TextStyle(fontSize: 11)),
                      pw.Text('(ผู้ช่วยศาสตราจารย์ ดร.ฉัตรณรงค์ศักดิ์ สุธรรมดี)', style: pw.TextStyle(font: fontBold, fontSize: 11)),
                      pw.Text('รองอธิการบดีฝ่ายวิชาการ ปฏิบัติราชการแทน', style: const pw.TextStyle(fontSize: 10.5)),
                      pw.Text('อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ', style: const pw.TextStyle(fontSize: 10.5)),
                      pw.Text('วดป............................................................', style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          pw.NewPage(),
          pw.Center(
            child: pw.Text(
              'ประมาณการค่าใช้จ่ายในการเดินทางไปราชการหน่วยงาน $faculty\nวันที่ไปราชการ ระหว่างวันที่ $start ถึง $end',
              style: pw.TextStyle(font: fontBold, fontSize: 12.5),
              textAlign: pw.TextAlign.center,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text('ประมาณการค่าใช้จ่าย', style: pw.TextStyle(font: fontBold, fontSize: 11)),
          pw.SizedBox(height: 4),

          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.6),
            columnWidths: const {
              0: const pw.FlexColumnWidth(0.6),
              1: const pw.FlexColumnWidth(2.2),
              2: const pw.FlexColumnWidth(0.9),
              3: const pw.FlexColumnWidth(1.1),
              4: const pw.FlexColumnWidth(1.1),
              5: const pw.FlexColumnWidth(1.1),
              6: const pw.FlexColumnWidth(0.8),
              7: const pw.FlexColumnWidth(1.2),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text('ที่', style: pw.TextStyle(font: fontBold, fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text('ชื่อ-สกุล', style: pw.TextStyle(font: fontBold, fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text('จำนวน\n(วัน)', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 8.5)))),
                  pw.Container(),
                  pw.Container(),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(2), child: pw.Text('ค่าใช้จ่าย', style: pw.TextStyle(font: fontBold, fontSize: 9.5)))),
                  pw.Container(),
                  pw.Container(),
                ],
              ),
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  pw.Container(),
                  pw.Container(),
                  pw.Container(),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(2), child: pw.Text('เบี้ยเลี้ยง', style: pw.TextStyle(font: fontBold, fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(2), child: pw.Text('ที่พัก', style: pw.TextStyle(font: fontBold, fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(2), child: pw.Text('พาหนะ', style: pw.TextStyle(font: fontBold, fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(2), child: pw.Text('อื่น ๆ', style: pw.TextStyle(font: fontBold, fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(2), child: pw.Text('รวม', style: pw.TextStyle(font: fontBold, fontSize: 9)))),
                ],
              ),
              for (int i = 0; i < travelers.length; i++)
                pw.TableRow(
                  children: [
                    pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text('${i + 1}', style: const pw.TextStyle(fontSize: 9)))),
                    pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text((travelers[i]['name'] ?? '').toString(), style: const pw.TextStyle(fontSize: 8.5))),
                    pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text((travelers[i]['days'] ?? daysCount).toString(), style: const pw.TextStyle(fontSize: 9)))),
                    pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(formatPdfCell(travelers[i]['allowance']), style: const pw.TextStyle(fontSize: 9)))),
                    pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(formatPdfCell(travelers[i]['accommodation']), style: const pw.TextStyle(fontSize: 9)))),
                    pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(formatPdfCell(travelers[i]['transport']), style: const pw.TextStyle(fontSize: 9)))),
                    pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(formatPdfCell(travelers[i]['other']), style: const pw.TextStyle(fontSize: 9)))),
                    pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(formatPdfCell(travelers[i]['total']), style: pw.TextStyle(font: fontBold, fontSize: 9)))),
                  ],
                ),
              pw.TableRow(
                children: [
                  pw.Container(),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text('รวมเงินทั้งสิ้น', style: pw.TextStyle(font: fontBold, fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text('$daysCount', style: const pw.TextStyle(fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(sumAllowance > 0 ? sumAllowance.toStringAsFixed(0) : '-', style: const pw.TextStyle(fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(sumAccommodation > 0 ? sumAccommodation.toStringAsFixed(0) : '-', style: const pw.TextStyle(fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(sumTransport > 0 ? sumTransport.toStringAsFixed(0) : '-', style: const pw.TextStyle(fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(sumOther > 0 ? sumOther.toStringAsFixed(0) : '-', style: const pw.TextStyle(fontSize: 9)))),
                  pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(grandTotal.toStringAsFixed(0), style: pw.TextStyle(font: fontBold, fontSize: 9)))),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),

          pw.Text('ประมาณการระยะทาง (ให้คูณ 4 บาท/ก.ม.)', style: pw.TextStyle(font: fontBold, fontSize: 10.5)),
          pw.SizedBox(height: 6),

          if (mapNetImage != null)
            pw.Container(
              height: 230,
              width: double.infinity,
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400)),
              child: pw.Image(mapNetImage, fit: pw.BoxFit.contain),
            )
          else
            pw.Container(
              height: 90,
              width: double.infinity,
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300)),
              child: pw.Text('(-ไม่มีภาพแผนที่ระยะทางแนบ-)', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
            ),

          pw.SizedBox(height: 12),
          pw.Text('รายการเอกสารแนบ', style: pw.TextStyle(font: fontBold, fontSize: 10.5)),
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 14),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('1. โครงการ/หนังสือต้นเรื่อง/หนังสือสั่งการ/เอกสารที่เกี่ยวข้องในการไปราชการ', style: const pw.TextStyle(fontSize: 9.5)),
                pw.Text('2. เอกสารการมอบหมายงาน/ภาระงาน ระหว่างเดินทางไปราชการ', style: const pw.TextStyle(fontSize: 9.5)),
                pw.Text('3. แผนงบประมาณที่ใช้', style: const pw.TextStyle(fontSize: 9.5)),
              ],
            ),
          ),
        ];
      },
    ),
  );

  if (attachNetImage != null) {
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 30),
        theme: pw.ThemeData.withFont(base: font, bold: fontBold),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Center(
                child: pw.Text(
                  'เอกสารแนบประกอบการไปราชการ (โปสเตอร์ประชาสัมพันธ์ / หนังสือเชิญ / โครงการ)',
                  style: pw.TextStyle(font: fontBold, fontSize: 13.5),
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('ผู้เดินทาง: $teacherName', style: const pw.TextStyle(fontSize: 10.5)),
                  pw.Text('สังกัด: $faculty', style: const pw.TextStyle(fontSize: 10.5)),
                ],
              ),
              pw.SizedBox(height: 2),
              pw.Text('เรื่อง: $reason', style: const pw.TextStyle(fontSize: 10.5)),
              pw.Text('ช่วงเวลา: ระหว่างวันที่ $start ถึง $end', style: const pw.TextStyle(fontSize: 10.5)),
              pw.Divider(thickness: 1, color: PdfColors.grey400),
              pw.SizedBox(height: 8),
              pw.Expanded(
                child: pw.Container(
                  width: double.infinity,
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
                  ),
                  child: pw.Image(attachNetImage!, fit: pw.BoxFit.contain),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  return pdf.save();
}

Future<Uint8List> buildTripWithoutExpensePdf({
  required PdfPageFormat format,
  required Map<String, dynamic> profile,
  required String category,
  required String reason,
  required String start,
  required String end,
  required Map<String, dynamic> stats,
  required Map<dynamic, dynamic> signers,
  Map<String, dynamic>? tripData,
  Uint8List? attachmentBytes,
  String? attachmentUrl,
}) async {
  final pdf = pw.Document();
  final font = await PdfGoogleFonts.sarabunRegular();
  final fontBold = await PdfGoogleFonts.sarabunBold();

  final teacherName = (tripData?['fullName'] ?? tripData?['full_name'] ?? '').toString().trim().isNotEmpty
      ? (tripData?['fullName'] ?? tripData?['full_name']).toString().trim()
      : '${profile['title'] ?? ''} ${profile['firstName'] ?? ''} ${profile['lastName'] ?? ''}'.trim();
  final position = getHighestPosition(tripData?['position'] ?? profile['position'] ?? 'อาจารย์', profile['positions']);
  final faculty = (tripData?['faculty'] ?? profile['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์').toString();
  String department = (tripData?['department'] ?? profile['department'] ?? '').toString().trim();
  if (department.isEmpty && tripData?['expenseItems'] is List) {
    for (final it in (tripData!['expenseItems'] as List)) {
      if (it is Map && it['__meta__'] is Map) {
        department = (it['__meta__']['department'] ?? '').toString().trim();
      }
    }
  }

  final String affiliationText = formatDepartmentAffiliation(position, department, faculty);

  final proposerName = (tripData?['proposerName'] ?? 'นางมาลินี วาสสามัคคี').toString();
  final tripLocation = (tripData?['location'] ?? '').toString();
  final transport = (tripData?['transport'] ?? 'รถยนต์ส่วนบุคคล').toString();
  final license = (tripData?['licensePlate'] ?? tripData?['license_plate'] ?? '').toString().trim();

  final List<dynamic> refDocsRaw = (tripData?['refDocList'] as List?) ?? [];
  final List<String> refDocs = refDocsRaw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();

  String attachUrl = (attachmentUrl ?? tripData?['attachmentUrl'] ?? tripData?['attachment_url'] ?? '').toString().trim();
  if (attachUrl.isEmpty && signers['attachment'] != null && signers['attachment'] is Map) {
    attachUrl = (signers['attachment']['url'] ?? '').toString().trim();
  }

  pw.ImageProvider? attachNetImage;
  if (attachmentBytes != null && attachmentBytes.isNotEmpty) {
    attachNetImage = pw.MemoryImage(attachmentBytes);
  } else if (attachUrl.isNotEmpty) {
    final lower = attachUrl.toLowerCase();
    if (lower.contains('.jpg') || lower.contains('.jpeg') || lower.contains('.png') || lower.contains('.webp')) {
      try {
        attachNetImage = await networkImage(attachUrl);
      } catch (_) {}
    }
  }

  final today = DateTime.now();
  final todayThai = '${today.day} ${thaiMonths[today.month]} ${today.year + 543}';

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 45, vertical: 32),
      theme: pw.ThemeData.withFont(base: font, bold: fontBold),
      build: (pw.Context context) {
        return [
          pw.Center(child: pw.Text('บันทึกข้อความ', style: pw.TextStyle(font: fontBold, fontSize: 24))),
          pw.SizedBox(height: 6),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('ส่วนราชการ: ', style: pw.TextStyle(font: fontBold, fontSize: 13)),
            pw.Expanded(child: pw.Text('$faculty สำนักงานคณบดี โทร 0 4481 5111 ต่อ 4100', style: const pw.TextStyle(fontSize: 13))),
          ]),
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Row(children: [pw.Text('ที่: ', style: pw.TextStyle(font: fontBold, fontSize: 13)), pw.Text('อว ..................................................', style: const pw.TextStyle(fontSize: 13))]),
            pw.Row(children: [pw.Text('วันที่: ', style: pw.TextStyle(font: fontBold, fontSize: 13)), pw.Text(todayThai, style: const pw.TextStyle(fontSize: 13))]),
          ]),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('เรื่อง: ', style: pw.TextStyle(font: fontBold, fontSize: 13)),
            pw.Expanded(child: pw.Text('ขออนุญาตไปราชการโดยไม่เบิกค่าใช้จ่ายในการเดินทางไปราชการ', style: pw.TextStyle(font: fontBold, fontSize: 13))),
          ]),
          pw.Divider(thickness: 1.2, color: PdfColors.black),
          pw.SizedBox(height: 4),

          pw.Row(children: [
            pw.Text('เรียน  ', style: pw.TextStyle(font: fontBold, fontSize: 13)),
            pw.Text('อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ', style: const pw.TextStyle(fontSize: 13)),
          ]),
          pw.SizedBox(height: 4),

          pw.Text('สรุปเรื่อง', style: pw.TextStyle(font: fontBold, fontSize: 13)),
          pw.RichText(
            textAlign: pw.TextAlign.justify,
            text: pw.TextSpan(
              style: const pw.TextStyle(fontSize: 12.5, lineSpacing: 3),
              children: [
                const pw.TextSpan(text: '          ด้วย'),
                pw.TextSpan(text: faculty),
                const pw.TextSpan(text: ' มีความประสงค์จะขออนุญาตให้ '),
                pw.TextSpan(text: teacherName.isEmpty ? '-' : teacherName, style: pw.TextStyle(font: fontBold)),
                pw.TextSpan(text: ' $affiliationText'),
                const pw.TextSpan(text: ' เดินทางไปราชการเพื่อ'),
                pw.TextSpan(text: reason.isEmpty ? '-' : reason),
                const pw.TextSpan(text: ' ระหว่างวันที่ '),
                pw.TextSpan(text: start.isEmpty ? '-' : start),
                const pw.TextSpan(text: ' ถึงวันที่ '),
                pw.TextSpan(text: end.isEmpty ? '-' : end),
                const pw.TextSpan(text: ' ณ '),
                pw.TextSpan(text: tripLocation.isEmpty ? '-' : tripLocation),
                const pw.TextSpan(text: ' โดยไม่เบิกค่าใช้จ่ายในการเดินทางไปราชการ'),
              ],
            ),
          ),
          pw.SizedBox(height: 6),

          pw.Text('ข้อกฎหมาย/ข้อมูลประกอบการพิจารณา/เอกสารที่เกี่ยวข้อง', style: pw.TextStyle(font: fontBold, fontSize: 13)),
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 20),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (refDocs.isNotEmpty)
                  for (int i = 0; i < refDocs.length; i++)
                    pw.Text('${i + 1}. ${refDocs[i]}', style: const pw.TextStyle(fontSize: 12))
                else
                  pw.Text('1. โครงการ/หนังสือสั่งการ/เอกสารที่เกี่ยวข้องในการไปราชการ', style: const pw.TextStyle(fontSize: 12)),
              ],
            ),
          ),
          pw.SizedBox(height: 6),

          pw.Text('จึงเรียนมาเพื่อโปรดพิจารณา', style: pw.TextStyle(font: fontBold, fontSize: 13)),
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 20),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('1. อนุญาตให้อาจารย์เดินทางไปราชการ ระหว่างวันที่ ${start.isEmpty ? "-" : start} ถึง ${end.isEmpty ? "-" : end}', style: const pw.TextStyle(fontSize: 12)),
                pw.Text('2. อนุญาตให้เดินทางด้วย $transport ${license.isEmpty ? "" : "หมายเลขทะเบียน $license"}', style: const pw.TextStyle(fontSize: 12)),
              ],
            ),
          ),
          pw.SizedBox(height: 12),

          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text('(ลงชื่อ).................................................................', style: const pw.TextStyle(fontSize: 12)),
                pw.SizedBox(height: 2),
                pw.Text('($proposerName)', style: pw.TextStyle(font: fontBold, fontSize: 12)),
                pw.Text('เจ้าหน้าที่บริหารงานทั่วไป', style: const pw.TextStyle(fontSize: 11.5)),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          pw.Text('(ต่อ)', style: pw.TextStyle(font: fontBold, fontSize: 12)),
          pw.SizedBox(height: 4),

          pw.Container(
            padding: const pw.EdgeInsets.all(6),
            decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.8)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('ความเห็นผู้บังคับบัญชาตามสายงาน', style: pw.TextStyle(font: fontBold, fontSize: 11.5)),
                pw.Text('เรียน อธิการบดี', style: const pw.TextStyle(fontSize: 11)),
                pw.Text('................................................................................................................', style: const pw.TextStyle(fontSize: 10)),
                pw.Text('................................................................................................................', style: const pw.TextStyle(fontSize: 10)),
                pw.SizedBox(height: 8),
                pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text('(ลงชื่อ).......................................................', style: const pw.TextStyle(fontSize: 11)),
                      pw.Text('(ผู้ช่วยศาสตราจารย์ ดร.สิริศักดิ์  อาจวิชัย)', style: pw.TextStyle(font: fontBold, fontSize: 11)),
                      pw.Text('คณบดีคณะศิลปศาสตร์และวิทยาศาสตร์', style: const pw.TextStyle(fontSize: 10.5)),
                      pw.Text('วดป............................................................', style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),

          pw.Container(
            padding: const pw.EdgeInsets.all(6),
            decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.8)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('การพิจารณา/สั่งการ', style: pw.TextStyle(font: fontBold, fontSize: 11.5)),
                pw.Text('อนุญาตให้อาจารย์ไปราชการ ระหว่างวันที่ ${start.isEmpty ? "-" : start} ถึง ${end.isEmpty ? "-" : end}', style: const pw.TextStyle(fontSize: 10.5)),
                pw.Text('อนุญาตให้เดินทางด้วย $transport ${license.isEmpty ? "" : "หมายเลขทะเบียน $license"}', style: const pw.TextStyle(fontSize: 10.5)),
                pw.Text('ให้สรุปรายงานการเดินทางไปราชการภายหลังจากเดินทางกลับทันที', style: const pw.TextStyle(fontSize: 10.5)),
                pw.Text('อื่นๆ........................................................................................................................................', style: const pw.TextStyle(fontSize: 10)),
                pw.SizedBox(height: 8),
                pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text('(ลงชื่อ).......................................................', style: const pw.TextStyle(fontSize: 11)),
                      pw.Text('(ผู้ช่วยศาสตราจารย์ ดร.ฉัตรณรงค์ศักดิ์ สุธรรมดี)', style: pw.TextStyle(font: fontBold, fontSize: 11)),
                      pw.Text('รองอธิการบดีฝ่ายวิชาการ ปฏิบัติราชการแทน', style: const pw.TextStyle(fontSize: 10.5)),
                      pw.Text('อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ', style: const pw.TextStyle(fontSize: 10.5)),
                      pw.Text('วดป............................................................', style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ];
      },
    ),
  );

  if (attachNetImage != null) {
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 30),
        theme: pw.ThemeData.withFont(base: font, bold: fontBold),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Center(
                child: pw.Text(
                  'เอกสารแนบประกอบการไปราชการ (โปสเตอร์ประชาสัมพันธ์ / หนังสือเชิญ / โครงการ)',
                  style: pw.TextStyle(font: fontBold, fontSize: 13.5),
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('ผู้เดินทาง: $teacherName', style: const pw.TextStyle(fontSize: 10.5)),
                  pw.Text('สังกัด: $faculty', style: const pw.TextStyle(fontSize: 10.5)),
                ],
              ),
              pw.SizedBox(height: 2),
              pw.Text('เรื่อง: $reason', style: const pw.TextStyle(fontSize: 10.5)),
              pw.Text('ช่วงเวลา: ระหว่างวันที่ $start ถึงวันที่ $end', style: const pw.TextStyle(fontSize: 10.5)),
              pw.Divider(thickness: 1, color: PdfColors.grey400),
              pw.SizedBox(height: 8),
              pw.Expanded(
                child: pw.Container(
                  width: double.infinity,
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
                  ),
                  child: pw.Image(attachNetImage!, fit: pw.BoxFit.contain),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  return pdf.save();
}

Future<Uint8List> buildSafePdf({
  required PdfPageFormat format,
  required Map<String, dynamic> profile,
  required bool isVacation,
  required String category,
  required String reason,
  required String start,
  required String end,
  required String days,
  required String lastStart,
  required String lastEnd,
  required String lastDays,
  required String contact,
  required String delegate,
  required Map<String, dynamic> stats,
  required Map<dynamic, dynamic> signers,
  String? attachmentUrl,
  Uint8List? attachmentBytes,
}) async {
  final pdf = pw.Document();
  final font = await PdfGoogleFonts.sarabunRegular();
  final fontBold = await PdfGoogleFonts.sarabunBold();

  final fullName = '${profile['title'] ?? ''} ${profile['firstName'] ?? ''} ${profile['lastName'] ?? ''}'.trim();
  final position = getHighestPosition(profile['position'] ?? 'อาจารย์', profile['positions']);
  final faculty = (profile['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์').toString();
  final int daysInt = int.tryParse(days) ?? 0;
  final today = DateTime.now();

  String valOrDash(String? val) {
    if (val != null && val.trim().isNotEmpty && val.trim() != '-') return ' $val ';
    return ' - ';
  }

  final stage1Signer = signers[1] ?? signers['1'];
  final stage2Signer = signers[2] ?? signers['2'];
  final stage3Signer = signers[3] ?? signers['3'];

  String attachUrl = (attachmentUrl ?? '').trim();
  if (attachUrl.isEmpty && signers['attachment'] != null && signers['attachment'] is Map) {
    attachUrl = (signers['attachment']['url'] ?? '').toString().trim();
  }

  pw.ImageProvider? attachNetImage;
  if (attachmentBytes != null && attachmentBytes.isNotEmpty) {
    attachNetImage = pw.MemoryImage(attachmentBytes);
  } else if (attachUrl.isNotEmpty) {
    final lower = attachUrl.toLowerCase();
    if (lower.contains('.jpg') || lower.contains('.jpeg') || lower.contains('.png') || lower.contains('.webp')) {
      try {
        attachNetImage = await networkImage(attachUrl);
      } catch (e) {
        debugPrint('Error loading attachment image in PDF: $e');
      }
    }
  }

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 25),
      theme: pw.ThemeData.withFont(base: font, bold: fontBold),
      build: (pw.Context context) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Center(
              child: pw.Text(isVacation ? 'แบบใบลาพักผ่อน' : 'แบบใบลาป่วย ลากิจส่วนตัว', style: pw.TextStyle(font: fontBold, fontSize: 16)),
            ),
            pw.SizedBox(height: 6),
            pw.Align(
              alignment: pw.Alignment.topRight,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('เขียนที่  มหาวิทยาลัยราชภัฏชัยภูมิ', style: const pw.TextStyle(fontSize: 10.5)),
                  pw.Text('วันที่   ${today.day}   เดือน   ${thaiMonths[today.month]}   พ.ศ.   ${today.year + 543}', style: const pw.TextStyle(fontSize: 10.5)),
                ],
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Text('เรื่อง   ขออนุญาต${isVacation ? "ลาพักผ่อน" : "ลา${valOrDash(category)}"}', style: pw.TextStyle(font: fontBold, fontSize: 11)),
            pw.Text('เรียน   อธิการบดีมหาวิทยาลัยราชภัฏชัยภูมิ', style: const pw.TextStyle(fontSize: 10.5)),
            pw.SizedBox(height: 6),

            if (!isVacation) ...[
              pw.RichText(
                text: pw.TextSpan(
                  style: const pw.TextStyle(fontSize: 10, lineSpacing: 3.5),
                  children: [
                    const pw.TextSpan(text: '        ข้าพเจ้า '),
                    pw.TextSpan(text: valOrDash(fullName), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' ตำแหน่ง '),
                    pw.TextSpan(text: valOrDash(position), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: '\nสังกัด '),
                    pw.TextSpan(text: valOrDash(faculty), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: '\nขอลา  '),
                    pw.TextSpan(text: category == 'ลาป่วย' ? '( / ) ป่วย เนื่องจาก ' : '(   ) ป่วย เนื่องจาก ', style: pw.TextStyle(font: category == 'ลาป่วย' ? fontBold : font)),
                    pw.TextSpan(text: category == 'ลาป่วย' ? valOrDash(reason) : ' - '),
                    const pw.TextSpan(text: '\n          '),
                    pw.TextSpan(text: category == 'ลากิจส่วนตัว' ? '( / ) กิจส่วนตัว เนื่องจาก ' : '(   ) กิจส่วนตัว เนื่องจาก ', style: pw.TextStyle(font: category == 'ลากิจส่วนตัว' ? fontBold : font)),
                    pw.TextSpan(text: category == 'ลากิจส่วนตัว' ? valOrDash(reason) : ' - '),
                    const pw.TextSpan(text: '\nตั้งแต่วันที่ '),
                    pw.TextSpan(text: valOrDash(start), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' ถึงวันที่ '),
                    pw.TextSpan(text: valOrDash(end), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' มีกำหนด '),
                    pw.TextSpan(text: valOrDash(days), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' วัน\nข้าพเจ้าได้ลา  (   ) ป่วย   (   ) กิจส่วนตัว  ครั้งสุดท้ายตั้งแต่วันที่ '),
                    pw.TextSpan(text: valOrDash(lastStart)),
                    const pw.TextSpan(text: ' ถึงวันที่ '),
                    pw.TextSpan(text: valOrDash(lastEnd)),
                    const pw.TextSpan(text: ' มีกำหนด '),
                    pw.TextSpan(text: valOrDash(lastDays)),
                    const pw.TextSpan(text: ' วัน\nในระหว่างลาจะติดต่อข้าพเจ้าได้ที่ '),
                    pw.TextSpan(text: valOrDash(contact)),
                    const pw.TextSpan(text: '\nซึ่งในระหว่างลานี้ ข้าพเจ้ามีภาระงานได้มอบหมายให้ '),
                    pw.TextSpan(text: valOrDash(delegate), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' เป็นผู้ดูแลปฏิบัติ และรับผิดชอบงาน แทนข้าพเจ้า'),
                  ],
                ),
              ),
            ] else ...[
              pw.RichText(
                text: pw.TextSpan(
                  style: const pw.TextStyle(fontSize: 10, lineSpacing: 3.5),
                  children: [
                    const pw.TextSpan(text: '        ข้าพเจ้า '),
                    pw.TextSpan(text: valOrDash(fullName), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' ตำแหน่ง '),
                    pw.TextSpan(text: valOrDash(position), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: '\nสังกัด '),
                    pw.TextSpan(text: valOrDash(faculty), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: '\nมีวันลาพักผ่อนสะสม '),
                    pw.TextSpan(text: ' ${stats['vacation_accumulated'] ?? 0} ', style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' วันทำการ  มีสิทธิลาพักผ่อนประจำปีนี้อีก '),
                    pw.TextSpan(text: ' ${stats['vacation_quota'] ?? 10} ', style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' วันทำการ  รวมเป็น '),
                    pw.TextSpan(text: ' ${((stats['vacation_accumulated'] ?? 0) as int) + ((stats['vacation_quota'] ?? 10) as int)} ', style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' วันทำการ\nขอลาพักผ่อนตั้งแต่วันที่ '),
                    pw.TextSpan(text: valOrDash(start), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' ถึงวันที่ '),
                    pw.TextSpan(text: valOrDash(end), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' มีกำหนด '),
                    pw.TextSpan(text: valOrDash(days), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' วัน\nในระหว่างลาจะติดต่อข้าพเจ้าได้ที่ '),
                    pw.TextSpan(text: valOrDash(contact)),
                    const pw.TextSpan(text: '\nซึ่งในระหว่างลานี้ ข้าพเจ้ามีภาระงานได้มอบหมายให้ '),
                    pw.TextSpan(text: valOrDash(delegate), style: pw.TextStyle(font: fontBold)),
                    const pw.TextSpan(text: ' เป็นผู้ดูแลปฏิบัติ และรับผิดชอบงาน แทนข้าพเจ้า'),
                  ],
                ),
              ),
            ],

            pw.SizedBox(height: 6),
            pw.Text('        จึงเรียนมาเพื่อโปรดพิจารณาอนุญาต', style: const pw.TextStyle(fontSize: 10)),
            pw.SizedBox(height: 8),

            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Column(
                  children: [
                    pw.Text('(ลงชื่อ).....................................................', style: const pw.TextStyle(fontSize: 9.5)),
                    pw.Text('(${fullName.isNotEmpty ? fullName : '-'})', style: pw.TextStyle(font: fontBold, fontSize: 9.5)),
                    pw.Text('ผู้ขออนุญาต/มอบหมายงาน', style: const pw.TextStyle(fontSize: 9)),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text('(ลงชื่อ).....................................................', style: const pw.TextStyle(fontSize: 9.5)),
                    pw.Text('(${delegate.trim().isNotEmpty && delegate.trim() != '-' ? delegate : '-'})', style: pw.TextStyle(font: fontBold, fontSize: 9.5)),
                    pw.Text('ผู้ดูแลรับผิดชอบ/รับมอบหมายงาน', style: const pw.TextStyle(fontSize: 9)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 8),

            pw.Text('สถิติการลาในปีงบประมาณ .................................', style: pw.TextStyle(font: fontBold, fontSize: 9.5)),
            pw.SizedBox(height: 3),

            if (!isVacation) ...[
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                columnWidths: const {
                  0: const pw.FlexColumnWidth(2.0),
                  1: const pw.FlexColumnWidth(1.2),
                  2: const pw.FlexColumnWidth(1.4),
                  3: const pw.FlexColumnWidth(1.2),
                  4: const pw.FlexColumnWidth(1.4),
                  5: const pw.FlexColumnWidth(1.2),
                  6: const pw.FlexColumnWidth(1.4),
                },
                children: [
                  pw.TableRow(
                    children: [
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(2), child: pw.Text('ประเภท', style: pw.TextStyle(font: fontBold, fontSize: 9))),
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(2), child: pw.Text('ลามาแล้ว\nครั้ง', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 8.5))),
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(2), child: pw.Text('ลามาแล้ว\nวันทำการ', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 8.5))),
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(2), child: pw.Text('ลาครั้งนี้\nครั้ง', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 8.5))),
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(2), child: pw.Text('ลาครั้งนี้\nวันทำการ', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 8.5))),
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(2), child: pw.Text('รวมเป็น\nครั้ง', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 8.5))),
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(2), child: pw.Text('รวมเป็น\nวันทำการ', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 8.5))),
                    ],
                  ),
                  pw.TableRow(
                    children: [
                      pw.Padding(padding: const pw.EdgeInsets.all(2.5), child: pw.Text('ลาป่วย', style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(formatPdfCell(stats['sick_count']), style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(formatPdfCell(stats['sick_days']), style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(category == 'ลาป่วย' ? (daysInt > 0 ? '1' : '-') : '-', style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(category == 'ลาป่วย' ? formatPdfCell(daysInt) : '-', style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(category == 'ลาป่วย' ? formatPdfCell(((stats['sick_count'] ?? 0) as int) + (daysInt > 0 ? 1 : 0)) : formatPdfCell(stats['sick_count']), style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(category == 'ลาป่วย' ? formatPdfCell(((stats['sick_days'] ?? 0) as int) + daysInt) : formatPdfCell(stats['sick_days']), style: const pw.TextStyle(fontSize: 9))),
                    ],
                  ),
                  pw.TableRow(
                    children: [
                      pw.Padding(padding: const pw.EdgeInsets.all(2.5), child: pw.Text('ลากิจส่วนตัว', style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(formatPdfCell(stats['personal_count']), style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(formatPdfCell(stats['personal_days']), style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(category == 'ลากิจส่วนตัว' ? (daysInt > 0 ? '1' : '-') : '-', style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(category == 'ลากิจส่วนตัว' ? formatPdfCell(daysInt) : '-', style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(category == 'ลากิจส่วนตัว' ? formatPdfCell(((stats['personal_count'] ?? 0) as int) + (daysInt > 0 ? 1 : 0)) : formatPdfCell(stats['personal_count']), style: const pw.TextStyle(fontSize: 9))),
                      pw.Center(child: pw.Text(category == 'ลากิจส่วนตัว' ? formatPdfCell(((stats['personal_days'] ?? 0) as int) + daysInt) : formatPdfCell(stats['personal_days']), style: const pw.TextStyle(fontSize: 9))),
                    ],
                  ),
                ],
              ),
            ] else ...[
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                children: [
                  pw.TableRow(
                    children: [
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(3), child: pw.Text('ลามาแล้ว (วันทำการ)', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 9))),
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(3), child: pw.Text('ลาครั้งนี้ (วันทำการ)', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 9))),
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(3), child: pw.Text('รวมเป็น (วันทำการ)', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 9))),
                      pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.all(3), child: pw.Text('คงเหลือวันลา (วันทำการ)', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fontBold, fontSize: 9))),
                    ],
                  ),
                  pw.TableRow(
                    children: [
                      pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(formatPdfCell(stats['vacation_used']), style: const pw.TextStyle(fontSize: 9)))),
                      pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(formatPdfCell(daysInt), style: const pw.TextStyle(fontSize: 9)))),
                      pw.Center(child: pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Text(formatPdfCell(((stats['vacation_used'] ?? 0) as int) + daysInt), style: const pw.TextStyle(fontSize: 9)))),
                      pw.Center(
                        child: pw.Padding(
                          padding: const pw.EdgeInsets.all(3),
                          child: pw.Text(
                            formatPdfCell((((stats['vacation_accumulated'] ?? 0) as int) + ((stats['vacation_quota'] ?? 10) as int)) - (((stats['vacation_used'] ?? 0) as int) + daysInt)),
                            style: pw.TextStyle(font: fontBold, fontSize: 9),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],

            pw.SizedBox(height: 6),
            pw.Text('● ความเห็นผู้บังคับบัญชาตามสายงาน', style: pw.TextStyle(font: fontBold, fontSize: 9.5)),
            pw.SizedBox(height: 3),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _buildSignerBox('เรียน อธิการบดี', stage3Signer),
                _buildSignerBox('เรียน อธิการบดี', stage2Signer),
                _buildSignerBox('เรียน อธิการบดี', stage1Signer),
              ],
            ),
          ],
        );
      },
    ),
  );

  if (attachNetImage != null) {
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 30),
        theme: pw.ThemeData.withFont(base: font, bold: fontBold),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Center(
                child: pw.Text(
                  'เอกสารหลักฐานประกอบการลา (ใบรับรองแพทย์ / เอกสารประกอบ)',
                  style: pw.TextStyle(font: fontBold, fontSize: 14),
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('ผู้ขอลา: $fullName', style: const pw.TextStyle(fontSize: 11)),
                  pw.Text('สังกัด: $faculty', style: const pw.TextStyle(fontSize: 11)),
                ],
              ),
              pw.SizedBox(height: 2),
              pw.Text('ประเภทการลา: $category   ช่วงเวลา: $start ถึง $end ($days วัน)', style: const pw.TextStyle(fontSize: 11)),
              pw.Divider(thickness: 1, color: PdfColors.grey400),
              pw.SizedBox(height: 8),
              pw.Expanded(
                child: pw.Container(
                  width: double.infinity,
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
                  ),
                  child: pw.Image(attachNetImage!, fit: pw.BoxFit.contain),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  return pdf.save();
}

pw.Widget _buildSignerBox(String titleText, dynamic signer) {
  final name = (signer != null && signer is Map) ? (signer['name'] ?? '-') : '-';
  final pos = (signer != null && signer is Map) ? (signer['position'] ?? '-') : '-';

  return pw.Container(
    width: 165,
    padding: const pw.EdgeInsets.all(5),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 0.5)),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(titleText, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5)),
        pw.SizedBox(height: 14),
        pw.Text('(ลงชื่อ)........................................', style: const pw.TextStyle(fontSize: 8)),
        pw.Text('($name)', style: const pw.TextStyle(fontSize: 8)),
        pw.Text('ตำแหน่ง $pos', style: const pw.TextStyle(fontSize: 8)),
        pw.Text('วดป..............................................', style: const pw.TextStyle(fontSize: 8)),
      ],
    ),
  );
}

pw.Widget _buildPdfExpenseLine({
  required String label,
  required String amount,
  required pw.Font font,
  bool isBold = false,
}) {
  final style = pw.TextStyle(font: font, fontSize: 12);
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Text(label, style: style),
        ),
        pw.SizedBox(
          width: 45,
          child: pw.Text('เป็นเงิน', style: style, textAlign: pw.TextAlign.right),
        ),
        pw.SizedBox(
          width: 65,
          child: pw.Text(amount, style: style, textAlign: pw.TextAlign.right),
        ),
        pw.SizedBox(
          width: 30,
          child: pw.Text('บาท', style: style, textAlign: pw.TextAlign.right),
        ),
      ],
    ),
  );
}
