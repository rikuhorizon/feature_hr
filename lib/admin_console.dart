import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// เชื่อมโยงไฟล์อื่นๆ ภายในโปรเจกต์
import 'global_state.dart';
import 'pdf_service.dart';
import 'profile_screens.dart';
import 'leave_screens.dart' hide thaiMonths, formatThaiDate, parseThaiDate;

// ====================================================
// ตัวแปลงวันที่ภาษาไทย (สำหรับ Admin Console)
// ====================================================
const List<String> thaiMonths = [
  '', 'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
  'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม'
];

String formatThaiDate(DateTime? d) {
  if (d == null) return '';
  return '${d.day}/${d.month}/${d.year + 543}';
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
    final slashParts = str.trim().split('/');
    if (slashParts.length >= 3) {
      final day = int.tryParse(slashParts[0]) ?? 1;
      final month = int.tryParse(slashParts[1]) ?? 1;
      int year = int.tryParse(slashParts[2]) ?? 2569;
      if (year > 2400) year -= 543;
      return DateTime(year, month, day);
    }
  } catch (_) {}
  return null;
}

// เรียงลำดับ Role จากใหญ่สุดไปเล็กสุด
const List<String> kSortedRoles = [
  'admin',
  'คณบดี',
  'รองคณบดี',
  'ผู้ช่วยคณบดี',
  'ประธานสาขาวิชา',
  'เจ้าหน้าที่',
  'อาจารย์',
];

// ====================================================
// ศูนย์ควบคุมผู้ดูแลระบบระดับสูง (Admin Console Dashboard)
// ====================================================
class AdminConsoleDashboard extends StatefulWidget {
  const AdminConsoleDashboard({super.key});

  @override
  State<AdminConsoleDashboard> createState() => _AdminConsoleDashboardState();
}

class _AdminConsoleDashboardState extends State<AdminConsoleDashboard> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  RealtimeChannel? _realtimeChannel;

  int _currentTabIndex = 0;

  List<Map<String, dynamic>> allUsers = [];
  List<Map<String, dynamic>> allRequests = [];
  bool isLoading = true;

  // ค้นหาและตัวกรอง
  String userSearchQuery = '';
  String pendingSearchQuery = '';
  String historySearchQuery = '';

  // ตัวกรองบุคลากรในหน้าแอดมิน
  String selectedUserTypeFilter = 'ทั้งหมด';
  String selectedAcademicTrackFilter = 'ทั้งหมด';
  String selectedPositionFilter = 'ทั้งหมด';
  String selectedRoleFilter = 'ทั้งหมด';
  String selectedBudgetFilter = 'ทั้งหมด';
  String selectedDepartmentFilter = 'ทั้งหมด';

  // ตัวกรองช่วงเวลาสำหรับแท็บต่างๆ
  String selectedStatTimeFilter = 'ทั้งหมด';
  String selectedPendingTimeFilter = 'ทั้งหมด';
  String selectedHistoryTimeFilter = 'ทั้งหมด';
  
  // วันที่กำหนดเองสำหรับแต่ละแท็บ
  DateTime? customStatStartDate;
  DateTime? customStatEndDate;
  
  DateTime? customPendingStartDate;
  DateTime? customPendingEndDate;

  DateTime? customHistoryStartDate;
  DateTime? customHistoryEndDate;

  String? processingUserId;
  String? processingReqId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this, initialIndex: 0);
    
    _tabController.addListener(() {
      if (_tabController.index != _currentTabIndex && mounted) {
        setState(() => _currentTabIndex = _tabController.index);
      }
    });

    _tabController.animation?.addListener(() {
      final animIndex = _tabController.animation!.value.round();
      if (animIndex != _currentTabIndex && mounted) {
        setState(() => _currentTabIndex = animIndex);
      }
    });

    _loadMasterData();
    _setupRealtimeSubscription();
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    _tabController.dispose();
    super.dispose();
  }

  void _setupRealtimeSubscription() {
    try {
      _realtimeChannel = supabase.channel('admin_master_realtime_sync')
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'profiles',
          callback: (payload) => _loadMasterData(silent: true),
        )
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'leave_requests',
          callback: (payload) => _loadMasterData(silent: true),
        )
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'leave_stats',
          callback: (payload) => _loadMasterData(silent: true),
        )
        ..subscribe();
    } catch (e) {
      debugPrint('Realtime subscription error: $e');
    }
  }

  Future<void> _loadMasterData({bool silent = false}) async {
    if (!silent) setState(() => isLoading = true);
    try {
      final usersRes = await supabase.from('profiles').select('*, leave_stats(*)');
      final requestsRes = await supabase.from('leave_requests').select().order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        allUsers = List<Map<String, dynamic>>.from(usersRes);
        allRequests = List<Map<String, dynamic>>.from(requestsRes);
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading master data: $e');
      if (mounted) {
        setState(() => isLoading = false);
        if (!silent) showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการโหลดข้อมูล: $e', isError: true);
      }
    }
  }

  DateTime? _getRequestDate(Map<String, dynamic> r) {
    if (r['created_at'] != null && r['created_at'].toString().isNotEmpty) {
      final dt = DateTime.tryParse(r['created_at'].toString());
      if (dt != null) return dt;
    }
    final s = (r['start'] ?? r['start_date'] ?? '').toString();
    return parseThaiDate(s);
  }

  bool _filterRequestByTime(Map<String, dynamic> r, String timeFilter, {DateTime? customStart, DateTime? customEnd}) {
    if (timeFilter == 'ทั้งหมด') return true;
    final dt = _getRequestDate(r);
    if (dt == null) return true;

    final now = DateTime.now();

    if (timeFilter == 'เดือนนี้') {
      return dt.year == now.year && dt.month == now.month;
    } else if (timeFilter == '30 วันล่าสุด') {
      return dt.isAfter(now.subtract(const Duration(days: 30)));
    } else if (timeFilter == 'ปีงบประมาณ 2570') {
      final startFY = DateTime(2026, 10, 1);
      final endFY = DateTime(2027, 9, 30, 23, 59, 59);
      return dt.isAfter(startFY.subtract(const Duration(seconds: 1))) && dt.isBefore(endFY.add(const Duration(seconds: 1)));
    } else if (timeFilter == 'ปีงบประมาณ 2569') {
      final startFY = DateTime(2025, 10, 1);
      final endFY = DateTime(2026, 9, 30, 23, 59, 59);
      return dt.isAfter(startFY.subtract(const Duration(seconds: 1))) && dt.isBefore(endFY.add(const Duration(seconds: 1)));
    } else if (timeFilter.startsWith('กำหนด')) {
      if (customStart != null) {
        final startBoundary = DateTime(customStart.year, customStart.month, customStart.day);
        if (dt.isBefore(startBoundary)) return false;
      }
      if (customEnd != null) {
        final endBoundary = DateTime(customEnd.year, customEnd.month, customEnd.day, 23, 59, 59);
        if (dt.isAfter(endBoundary)) return false;
      }
      return true;
    }
    return true;
  }

  void _navigateToPersonnelWithFilter({
    String? typeFilter,
    String? trackFilter,
    String? positionFilter,
    String? roleFilter,
    String? budgetFilter,
    String? departmentFilter,
  }) {
    setState(() {
      if (typeFilter != null) selectedUserTypeFilter = typeFilter;
      if (trackFilter != null) selectedAcademicTrackFilter = trackFilter;
      if (positionFilter != null) selectedPositionFilter = positionFilter;
      if (roleFilter != null) selectedRoleFilter = roleFilter;
      if (budgetFilter != null) selectedBudgetFilter = budgetFilter;
      if (departmentFilter != null) selectedDepartmentFilter = departmentFilter;
      _currentTabIndex = 1;
    });
    _tabController.animateTo(1);
  }



  void _showEditRequestDialog(Map<String, dynamic> req) {
    final String category = (req['category'] ?? '').toString();
    final bool isTrip = req['is_trip'] == true || req['isTrip'] == true || category.contains('ราชการ');
    final bool isVacation = req['is_vacation'] == true || req['isVacation'] == true || category == 'ลาพักผ่อน';

    if (isTrip) {
      final bool isWithExpense = !category.contains('ไม่เบิก') &&
          ((req['isExpenseClaim'] == true) ||
           (req['is_expense_claim'] == true) ||
           category.contains('เบิกค่าใช้จ่าย'));

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => OfficialTripPage(
            profile: appUserData,
            stats: appLeaveStats,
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
              await _loadMasterData(silent: true);
              if (mounted) {
                showAppSnackBar(context, message: 'บันทึกการแก้ไขข้อมูลไปราชการเรียบร้อยแล้ว');
              }
            },
          ),
        ),
      );
    } else if (isVacation) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => VacationLeavePage(
            profile: appUserData,
            stats: appLeaveStats,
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
              await _loadMasterData(silent: true);
              if (mounted) {
                showAppSnackBar(context, message: 'บันทึกการแก้ไขใบลาพักผ่อนเรียบร้อยแล้ว');
              }
            },
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => SickOrPersonalLeavePage(
            profile: appUserData,
            stats: appLeaveStats,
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
              await _loadMasterData(silent: true);
              if (mounted) {
                showAppSnackBar(context, message: 'บันทึกการแก้ไขข้อมูลใบลาเรียบร้อยแล้ว');
              }
            },
          ),
        ),
      );
    }
  }

  void _showDrillDownRequestListDialog({
    required String title,
    required String groupName,
    required List<Map<String, dynamic>> requests,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.indigo.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.assignment, color: Colors.indigo, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  Text('หมวด: $groupName (${requests.length} รายการ)', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 650,
          height: 440,
          child: requests.isEmpty
              ? const Center(child: Text('ไม่มีรายการคำร้องในช่วงเวลาที่เลือก', style: TextStyle(color: Colors.grey)))
              : ListView.separated(
                  itemCount: requests.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final r = requests[index];
                    final name = r['full_name'] ?? '-';
                    final category = r['category'] ?? '-';
                    final status = r['status'] ?? '-';
                    final start = r['start_date'] ?? '-';
                    final end = r['end_date'] ?? '-';
                    final days = r['days'] ?? '0';

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      title: Text('$name ($category)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                      subtitle: Text('ช่วงเวลา: $start ถึง $end ($days วัน) • สถานะ: $status', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_note, color: Colors.blue, size: 20),
                            tooltip: 'แก้ไขรายละเอียดคำขอ',
                            onPressed: () {
                              Navigator.pop(ctx);
                              _showEditRequestDialog(r);
                            },
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF1B5E20),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            ),
                            icon: const Icon(Icons.picture_as_pdf, size: 14),
                            label: const Text('ดู PDF', style: TextStyle(fontSize: 11)),
                            onPressed: () => _openAdminPdfPreview(r),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด')),
        ],
      ),
    );
  }

  void _openAdminPdfPreview(Map<String, dynamic> req) {
    final Map<int, Map<String, String>> safeSigners = {};
    if (req['signers'] != null && req['signers'] is Map) {
      (req['signers'] as Map).forEach((k, v) {
        final intKey = k is int ? k : (int.tryParse(k.toString()) ?? 0);
        if (v is Map) {
          safeSigners[intKey] = Map<String, String>.from(v);
        }
      });
    }

    final bool isTripReq = req['isTrip'] == true || req['is_trip'] == true;
    final String category = (req['category'] ?? '').toString();
    final bool isWithExp = !category.contains('ไม่เบิก') &&
        (category.contains('เบิกค่าใช้จ่าย') ||
         req['isExpenseClaim'] == true ||
         req['is_expense_claim'] == true);
    final String fullName = (req['fullName'] ?? req['full_name'] ?? '').toString();
    final String start = (req['start'] ?? req['start_date'] ?? '').toString();
    final String end = (req['end'] ?? req['end_date'] ?? '').toString();
    final String days = (req['days'] ?? '').toString();
    final rawSigners = (req['signers'] as Map<dynamic, dynamic>?) ?? {};
    final attachUrl = (rawSigners['attachment']?['url'] ?? req['attachmentUrl'] ?? (!isTripReq ? req['route_map_url'] : '') ?? '').toString().trim();

    final matchedUser = allUsers.firstWhere(
      (u) => u['id'] == req['user_id'],
      orElse: () => <String, dynamic>{},
    );
    final String userDept = (req['department'] ?? matchedUser['department'] ?? appUserData['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์').toString();
    final String highestPos = getHighestPosition(req['position'] ?? matchedUser['position'] ?? 'อาจารย์', matchedUser['positions']);
    final Map<String, dynamic> enrichedTripData = {
      ...req,
      'department': userDept,
      'position': highestPos,
    };

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfViewScreen(
          title: 'เอกสาร: $fullName ($category)',
          builder: (format) {
            if (isTripReq) {
              if (isWithExp) {
                return buildTripWithExpensePdf(
                  format: format,
                  profile: {
                    'title': '',
                    'firstName': fullName,
                    'lastName': '',
                    'faculty': req['faculty'] ?? '',
                    'department': userDept,
                    'position': highestPos,
                  },
                  category: category,
                  reason: req['reason'] ?? '',
                  start: start,
                  end: end,
                  stats: appLeaveStats,
                  signers: safeSigners,
                  tripData: enrichedTripData,
                  attachmentUrl: attachUrl,
                );
              } else {
                return buildTripWithoutExpensePdf(
                  format: format,
                  profile: {
                    'title': '',
                    'firstName': fullName,
                    'lastName': '',
                    'faculty': req['faculty'] ?? '',
                    'department': userDept,
                    'position': highestPos,
                  },
                  category: category,
                  reason: req['reason'] ?? '',
                  start: start,
                  end: end,
                  stats: appLeaveStats,
                  signers: safeSigners,
                  tripData: enrichedTripData,
                  attachmentUrl: attachUrl,
                );
              }
            } else {
              return buildSafePdf(
                format: format,
                profile: {
                  'title': '',
                  'firstName': fullName,
                  'lastName': '',
                  'faculty': req['faculty'] ?? '',
                  'department': userDept,
                  'position': highestPos,
                },
                isVacation: req['isVacation'] == true || req['is_vacation'] == true,
                category: category,
                reason: req['reason'] ?? '',
                start: start,
                end: end,
                days: days,
                lastStart: (req['lastStart'] ?? req['last_start'] ?? '-').toString(),
                lastEnd: (req['lastEnd'] ?? req['last_end'] ?? '-').toString(),
                lastDays: (req['lastDays'] ?? req['last_days'] ?? '-').toString(),
                contact: (req['contact'] ?? '-').toString(),
                delegate: (req['delegate'] ?? '-').toString(),
                stats: appLeaveStats,
                signers: safeSigners,
                attachmentUrl: attachUrl,
              );
            }
          },
        ),
      ),
    );
  }

  Widget _buildTimeFilterBar({
    required String currentValue,
    required ValueChanged<String> onChanged,
    required DateTime? customStart,
    required DateTime? customEnd,
    required Function(DateTime? start, DateTime? end) onCustomDatePicked,
  }) {
    final options = ['ทั้งหมด', 'ปีงบประมาณ 2570', 'ปีงบประมาณ 2569', 'เดือนนี้', '30 วันล่าสุด', 'กำหนดเวลาเอง'];
    final isCustom = currentValue.startsWith('กำหนด');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('กรองช่วงเวลา:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0F172A))),
            ...options.map((opt) {
              final isSel = (opt == 'กำหนดเวลาเอง') ? isCustom : (currentValue == opt);
              return ChoiceChip(
                label: Text(opt),
                selected: isSel,
                selectedColor: const Color(0xFF1B5E20),
                labelStyle: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                  color: isSel ? Colors.white : Colors.black87,
                ),
                onSelected: (val) {
                  if (val) onChanged(opt);
                },
              );
            }),
          ],
        ),
        if (isCustom) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.date_range_rounded, size: 17, color: Color(0xFF1B5E20)),
                    SizedBox(width: 6),
                    Text('ระบุช่วงวันที่ต้องการดูข้อมูล (เลือก 2 ช่อง):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Color(0xFF0F172A))),
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isSmall = constraints.maxWidth < 540;

                    final startBtn = OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: Colors.white,
                        side: BorderSide(color: customStart != null ? const Color(0xFF1B5E20) : Colors.grey.shade300),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.calendar_today, size: 15, color: Color(0xFF1B5E20)),
                      label: Text(
                        customStart == null ? 'ตั้งแต่วันที่ *' : 'ตั้งแต่: ${formatThaiDate(customStart)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: customStart != null ? FontWeight.bold : FontWeight.normal,
                          color: const Color(0xFF0F172A),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: customStart ?? DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          onCustomDatePicked(picked, customEnd);
                          onChanged('กำหนดเวลาเอง');
                        }
                      },
                    );

                    final endBtn = OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: Colors.white,
                        side: BorderSide(color: customEnd != null ? const Color(0xFF1B5E20) : Colors.grey.shade300),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.event, size: 15, color: Color(0xFF1B5E20)),
                      label: Text(
                        customEnd == null ? 'ถึงวันที่ *' : 'ถึง: ${formatThaiDate(customEnd)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: customEnd != null ? FontWeight.bold : FontWeight.normal,
                          color: const Color(0xFF0F172A),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: customEnd ?? (customStart ?? DateTime.now()),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          onCustomDatePicked(customStart, picked);
                          onChanged('กำหนดเวลาเอง');
                        }
                      },
                    );

                    final clearBtn = (customStart != null || customEnd != null)
                        ? TextButton.icon(
                            icon: const Icon(Icons.clear, size: 16, color: Colors.red),
                            label: const Text('ล้างวันที่', style: TextStyle(color: Colors.red, fontSize: 12)),
                            onPressed: () {
                              onCustomDatePicked(null, null);
                              onChanged('กำหนดเวลาเอง');
                            },
                          )
                        : const SizedBox();

                    if (isSmall) {
                      return Column(
                        children: [
                          SizedBox(width: double.infinity, child: startBtn),
                          const SizedBox(height: 8),
                          SizedBox(width: double.infinity, child: endBtn),
                          if (customStart != null || customEnd != null) ...[
                            const SizedBox(height: 6),
                            clearBtn,
                          ],
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: startBtn),
                        const SizedBox(width: 8),
                        Expanded(child: endBtn),
                        if (customStart != null || customEnd != null) ...[
                          const SizedBox(width: 8),
                          clearBtn,
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUserLiveStatusBadge(Map<String, dynamic> user) {
    if (user['is_active'] == false) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.red.shade300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.block_rounded, size: 13, color: Colors.red.shade800),
            const SizedBox(width: 4),
            Text(
              'ระงับการใช้งาน',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.red.shade900),
            ),
          ],
        ),
      );
    }
    final userId = user['id'];
    final userReqs = allRequests.where((r) => r['user_id'] == userId).toList();

    final activeApproved = userReqs.where((r) => r['status'].toString().contains('อนุมัติ')).toList();
    if (activeApproved.isNotEmpty) {
      final current = activeApproved.first;
      final category = current['category'] ?? 'ลา';
      final dates = '${current['start_date']} - ${current['end_date']}';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.purple.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.purple.shade200),
        ),
        child: Text(
          '$category\n($dates)',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.purple.shade900),
        ),
      );
    }

    final pendingReqs = userReqs.where((r) => r['status'] == 'กำลังดำเนินการ').toList();
    if (pendingReqs.isNotEmpty) {
      final p = pendingReqs.first;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.amber.shade300),
        ),
        child: Text(
          'รออนุมัติ: ${p['category']}',
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5E9),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: const Text(
        'ปกติ (ปฏิบัติงาน)',
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20)),
      ),
    );
  }

  void _editUserProfileDialog(Map<String, dynamic> user) {
    final rawTitle = (user['title'] ?? 'อาจารย์').toString().trim();
    String title = kThaiTitles.contains(rawTitle) ? rawTitle : (kThaiTitles.isNotEmpty ? kThaiTitles.first : 'อาจารย์');
    String titleEn = user['title_en'] ?? (kTitleMapping[title] ?? 'Lect.');
    String nationality = (user['nationality'] == 'ต่างชาติ') ? 'ต่างชาติ' : 'ไทย';

    List<String> selectedPositions = ['อาจารย์'];
    final rawPositions = user['positions'];
    if (rawPositions is List && rawPositions.isNotEmpty) {
      selectedPositions = rawPositions.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    } else {
      final curPos = (user['position'] ?? 'อาจารย์').toString().trim();
      if (curPos.contains(',')) {
        selectedPositions = curPos.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      } else if (curPos.isNotEmpty) {
        selectedPositions = [curPos];
      }
    }
    if (selectedPositions.isEmpty) selectedPositions = ['อาจารย์'];

    String trackVal = (user['academic_track'] ?? user['academicTrack'] ?? '').toString().trim();
    String academicTrack = trackVal.contains('สนับสนุน') ? 'สนับสนุน' : 'สอน';

    String rawType = (user['type'] ?? 'ข้าราชการ').toString().trim();
    String contractBudgetSource = rawType.contains('รายได้') ? 'งบประมาณรายได้' : 'งบประมาณแผ่นดิน';
    String type = 'ข้าราชการ';
    if (rawType.contains('อัตราจ้าง')) {
      type = 'พนักงานอัตราจ้าง';
    } else if (rawType.contains('มหาวิทยาลัย') || rawType.contains('มหาลัย')) {
      type = 'พนักงานประจำมหาวิทยาลัย';
    }

    String faculty = user['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์';
    String rawDept = (user['department'] ?? '').toString().trim();
    String department = kFacultyDepartments.contains(rawDept) ? rawDept : kFacultyDepartments.first;

    final employeeIdCtrl = TextEditingController(text: user['id'] ?? '');
    final firstNameCtrl = TextEditingController(text: user['first_name'] ?? '');
    final lastNameCtrl = TextEditingController(text: user['last_name'] ?? '');
    final firstNameEnCtrl = TextEditingController(text: user['first_name_en'] ?? '');
    final lastNameEnCtrl = TextEditingController(text: user['last_name_en'] ?? '');
    final idCardOrPassportCtrl = TextEditingController(text: user['id_card_or_passport'] ?? '');
    final phoneCtrl = TextEditingController(text: user['phone'] ?? '');
    final emailCtrl = TextEditingController(text: user['email'] ?? '');
    
    final registeredAddressCtrl = TextEditingController(text: user['registered_address'] ?? user['address'] ?? '');
    final contactAddressCtrl = TextEditingController(text: user['contact_address'] ?? user['address'] ?? '');
    bool isSameAddress = registeredAddressCtrl.text.isNotEmpty && registeredAddressCtrl.text == contactAddressCtrl.text;

    String birthDateStr = user['birth_date'] ?? '';
    String ageStr = (user['age'] ?? '').toString();

    DateTime? selectedWorkStartDate = parseWorkDate(user['work_start_date'] ?? user['workStartDate']);
    final initDur = calculateWorkDuration(
      selectedWorkStartDate ?? user['work_start_date'],
      fallbackYears: int.tryParse((user['work_years'] ?? user['workYears'] ?? 0).toString()) ?? 0,
      fallbackMonths: int.tryParse((user['work_months'] ?? user['workMonths'] ?? 0).toString()) ?? 0,
    );
    int calculatedWorkYears = initDur['years'] ?? 0;
    int calculatedWorkMonths = initDur['months'] ?? 0;

    Uint8List? img1Bytes;
    Uint8List? img2Bytes;
    String img1Url = user['profile_image1_url'] ?? '';
    String img2Url = user['profile_image2_url'] ?? '';
    String contractName = user['contract_file_name'] ?? '';
    String contractUrl = user['contract_file_url'] ?? '';
    String cvName = user['cv_file_name'] ?? '';
    String cvUrl = user['cv_file_url'] ?? '';

    bool isUploadingImg1 = false;
    bool isUploadingImg2 = false;
    bool isUploadingContract = false;
    bool isUploadingCv = false;
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          Future<void> pickImage(bool isFirst) async {
            final result = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
            if (result != null && result.files.single.bytes != null) {
              setDialogState(() {
                if (isFirst) {
                  isUploadingImg1 = true;
                } else {
                  isUploadingImg2 = true;
                }
              });
              final bytes = result.files.single.bytes!;
              final ext = result.files.single.extension ?? 'jpg';
              final safePath = isFirst 
                  ? '${user['id']}_white_${DateTime.now().millisecondsSinceEpoch}.$ext' 
                  : '${user['id']}_suit_${DateTime.now().millisecondsSinceEpoch}.$ext';

              final uploadedUrl = await SupabaseDataService.uploadStorageFile(
                bucket: 'avatars',
                path: safePath,
                bytes: bytes,
              );

              setDialogState(() {
                if (isFirst) {
                  isUploadingImg1 = false;
                  img1Bytes = bytes;
                  if (uploadedUrl != null) img1Url = uploadedUrl;
                } else {
                  isUploadingImg2 = false;
                  img2Bytes = bytes;
                  if (uploadedUrl != null) img2Url = uploadedUrl;
                }
              });
            }
          }

          Future<void> pickContract() async {
            final result = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
            if (result != null && result.files.single.bytes != null) {
              setDialogState(() => isUploadingContract = true);
              final bytes = result.files.single.bytes!;
              final originalName = result.files.single.name;
              final ext = result.files.single.extension ?? 'pdf';
              final safePath = '${user['id']}_contract_${DateTime.now().millisecondsSinceEpoch}.$ext';

              final uploadedUrl = await SupabaseDataService.uploadStorageFile(
                bucket: 'contracts',
                path: safePath,
                bytes: bytes,
              );

              setDialogState(() {
                isUploadingContract = false;
                contractName = originalName;
                if (uploadedUrl != null) contractUrl = uploadedUrl;
              });
            }
          }

          Future<void> pickCv() async {
            final result = await FilePicker.platform.pickFiles(
              type: FileType.custom,
              allowedExtensions: ['pdf', 'doc', 'docx'],
              withData: true,
            );
            if (result != null && result.files.single.bytes != null) {
              setDialogState(() => isUploadingCv = true);
              final bytes = result.files.single.bytes!;
              final originalName = result.files.single.name;
              final ext = result.files.single.extension ?? 'pdf';
              final safePath = '${user['id']}_cv_${DateTime.now().millisecondsSinceEpoch}.$ext';

              final uploadedUrl = await SupabaseDataService.uploadStorageFile(
                bucket: 'cv_files',
                path: safePath,
                bytes: bytes,
              );

              setDialogState(() {
                isUploadingCv = false;
                cvName = originalName;
                if (uploadedUrl != null) cvUrl = uploadedUrl;
              });
            }
          }

          void pickBirthDate() async {
            final picked = await showDatePicker(
              context: context,
              locale: const Locale('th', 'TH'),
              initialDate: DateTime(1995, 1, 1),
              firstDate: DateTime(1950),
              lastDate: DateTime.now(),
            );
            if (picked != null) {
              setDialogState(() {
                birthDateStr = '${picked.day}/${picked.month}/${picked.year + 543}';
                final today = DateTime.now();
                int age = today.year - picked.year;
                if (today.month < picked.month || (today.month == picked.month && today.day < picked.day)) {
                  age--;
                }
                ageStr = '$age';
              });
            }
          }

          void pickWorkStartDate() async {
            final picked = await showDatePicker(
              context: context,
              locale: const Locale('th', 'TH'),
              initialDate: selectedWorkStartDate ?? DateTime(2020, 1, 1),
              firstDate: DateTime(1975),
              lastDate: DateTime.now(),
            );
            if (picked != null) {
              setDialogState(() {
                selectedWorkStartDate = picked;
                final dur = calculateWorkDuration(picked);
                calculatedWorkYears = dur['years'] ?? 0;
                calculatedWorkMonths = dur['months'] ?? 0;
              });
            }
          }

          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 860,
                maxHeight: MediaQuery.of(context).size.height * 0.92,
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'แก้ไขข้อมูล: ${user['first_name'] ?? ''} ${user['last_name'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const Divider(height: 20),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('1. รูปถ่ายประจำตัว (2 รูป)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    children: [
                                      CircleAvatar(
                                        radius: 38,
                                        backgroundColor: Colors.grey.shade100,
                                        backgroundImage: img1Bytes != null
                                            ? MemoryImage(img1Bytes!)
                                            : (img1Url.isNotEmpty ? NetworkImage(img1Url) as ImageProvider : null),
                                        child: img1Bytes == null && img1Url.isEmpty ? const Icon(Icons.person, size: 36, color: Colors.blueGrey) : null,
                                      ),
                                      const SizedBox(height: 8),
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(backgroundColor: Colors.grey[200], foregroundColor: Colors.black87),
                                        icon: isUploadingImg1
                                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black87))
                                            : const Icon(Icons.upload_file, size: 15),
                                        label: Text(isUploadingImg1 ? 'กำลังอัปโหลด...' : 'รูปชุดขาว', style: const TextStyle(fontSize: 11.5)),
                                        onPressed: isUploadingImg1 ? null : () => pickImage(true),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    children: [
                                      CircleAvatar(
                                        radius: 38,
                                        backgroundColor: Colors.grey.shade100,
                                        backgroundImage: img2Bytes != null
                                            ? MemoryImage(img2Bytes!)
                                            : (img2Url.isNotEmpty ? NetworkImage(img2Url) as ImageProvider : null),
                                        child: img2Bytes == null && img2Url.isEmpty ? const Icon(Icons.person_outline, size: 36, color: Colors.blueGrey) : null,
                                      ),
                                      const SizedBox(height: 8),
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(backgroundColor: Colors.grey[200], foregroundColor: Colors.black87),
                                        icon: isUploadingImg2
                                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black87))
                                            : const Icon(Icons.upload_file, size: 15),
                                        label: Text(isUploadingImg2 ? 'กำลังอัปโหลด...' : 'รูปชุดสูท', style: const TextStyle(fontSize: 11.5)),
                                        onPressed: isUploadingImg2 ? null : () => pickImage(false),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 28),

                            const Text('2. จัดการเอกสารสัญญาจ้างและ CV', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: Colors.teal.shade50.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.teal.shade200)),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      contractName.isNotEmpty ? '[สัญญาจ้าง] $contractName' : 'ยังไม่มีไฟล์สัญญาจ้าง',
                                      style: TextStyle(color: contractName.isNotEmpty ? Colors.black87 : Colors.grey, fontSize: 12.5, fontWeight: contractName.isNotEmpty ? FontWeight.w600 : FontWeight.normal),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
                                    icon: isUploadingContract
                                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                        : const Icon(Icons.attach_file, size: 16),
                                    label: Text(isUploadingContract ? 'กำลังอัปโหลด...' : 'อัปโหลดสัญญา'),
                                    onPressed: isUploadingContract ? null : pickContract,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: Colors.indigo.shade50.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.indigo.shade200)),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      cvName.isNotEmpty ? '[CV] $cvName' : 'ยังไม่มีไฟล์ CV',
                                      style: TextStyle(color: cvName.isNotEmpty ? Colors.black87 : Colors.grey, fontSize: 12.5, fontWeight: cvName.isNotEmpty ? FontWeight.w600 : FontWeight.normal),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo, foregroundColor: Colors.white),
                                    icon: isUploadingCv
                                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                        : const Icon(Icons.upload_file, size: 16),
                                    label: Text(isUploadingCv ? 'กำลังอัปโหลด...' : 'อัปโหลด CV'),
                                    onPressed: isUploadingCv ? null : pickCv,
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 28),

                            const Text('3. แก้ไขข้อมูลส่วนบุคคล (แอดมินแก้ไขได้ทุกช่อง)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 12),

                            LayoutBuilder(
                              builder: (context, constraints) {
                                final isNarrow = constraints.maxWidth < 500;
                                final titleField = DropdownButtonFormField<String>(
                                  value: kThaiTitles.contains(title) ? title : kThaiTitles.first,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'คำนำหน้า (TH)', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                                  items: kThaiTitles.map((t) => DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis))).toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setDialogState(() {
                                        title = val;
                                        titleEn = kTitleMapping[val] ?? '';
                                      });
                                    }
                                  },
                                );
                                final fNameField = TextField(
                                  controller: firstNameCtrl,
                                  decoration: const InputDecoration(labelText: 'ชื่อ (ภาษาไทย) *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                );
                                final lNameField = TextField(
                                  controller: lastNameCtrl,
                                  decoration: const InputDecoration(labelText: 'นามสกุล (ภาษาไทย) *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                );
                                if (isNarrow) {
                                  return Column(children: [titleField, const SizedBox(height: 10), fNameField, const SizedBox(height: 10), lNameField]);
                                }
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(flex: 2, child: titleField),
                                    const SizedBox(width: 8),
                                    Expanded(flex: 3, child: fNameField),
                                    const SizedBox(width: 8),
                                    Expanded(flex: 3, child: lNameField),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),

                            LayoutBuilder(
                              builder: (context, constraints) {
                                final isNarrow = constraints.maxWidth < 500;
                                final titleEnField = TextFormField(
                                  initialValue: titleEn,
                                  key: ValueKey(titleEn),
                                  readOnly: true,
                                  decoration: const InputDecoration(labelText: 'Title (EN)', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF5F5F5), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                                );
                                final fNameEnField = TextField(
                                  controller: firstNameEnCtrl,
                                  decoration: const InputDecoration(labelText: 'First Name (EN)', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                );
                                final lNameEnField = TextField(
                                  controller: lastNameEnCtrl,
                                  decoration: const InputDecoration(labelText: 'Last Name (EN)', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                );
                                if (isNarrow) {
                                  return Column(children: [titleEnField, const SizedBox(height: 10), fNameEnField, const SizedBox(height: 10), lNameEnField]);
                                }
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(flex: 2, child: titleEnField),
                                    const SizedBox(width: 8),
                                    Expanded(flex: 3, child: fNameEnField),
                                    const SizedBox(width: 8),
                                    Expanded(flex: 3, child: lNameEnField),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),

                            buildPositionSelectorField(
                              context: context,
                              selectedPositions: selectedPositions,
                              onPositionsChanged: (list) => setDialogState(() => selectedPositions = list),
                            ),
                            const SizedBox(height: 12),

                            TextField(
                              controller: employeeIdCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(
                                labelText: 'รหัสพนักงาน (Admin สามารถแก้ไขได้) *',
                                prefixIcon: Icon(Icons.badge_outlined, size: 20),
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                            ),
                            const SizedBox(height: 12),

                            LayoutBuilder(
                              builder: (context, constraints) {
                                final isNarrow = constraints.maxWidth < 480;
                                final natField = DropdownButtonFormField<String>(
                                  value: nationality,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'สัญชาติ', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                                  items: const ['ไทย', 'ต่างชาติ'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setDialogState(() {
                                        nationality = val;
                                        idCardOrPassportCtrl.clear();
                                      });
                                    }
                                  },
                                );
                                final idField = SquareBoxIdInput(
                                  controller: idCardOrPassportCtrl,
                                  isThai: nationality == 'ไทย',
                                  readOnly: false,
                                );
                                if (isNarrow) {
                                  return Column(children: [natField, const SizedBox(height: 10), idField]);
                                }
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(width: 125, child: natField),
                                    const SizedBox(width: 10),
                                    Expanded(child: idField),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),

                            Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                                    icon: const Icon(Icons.calendar_month, size: 18),
                                    label: Text(birthDateStr.isEmpty ? 'เลือกวันเกิด' : 'วันเกิด: $birthDateStr'),
                                    onPressed: pickBirthDate,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: Container(
                                    height: 48,
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade400), borderRadius: BorderRadius.circular(8), color: Colors.grey[100]),
                                    alignment: Alignment.centerLeft,
                                    child: Text(ageStr.isEmpty ? 'อายุ: - ปี' : 'อายุ: $ageStr ปี', style: const TextStyle(fontWeight: FontWeight.bold)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            LayoutBuilder(
                              builder: (context, constraints) {
                                final phoneField = TextField(
                                  controller: phoneCtrl,
                                  maxLength: 10,
                                  keyboardType: TextInputType.phone,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: const InputDecoration(labelText: 'เบอร์โทรศัพท์ (10 หลัก)', border: OutlineInputBorder(), counterText: '', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                );
                                final emailField = TextField(
                                  controller: emailCtrl,
                                  decoration: const InputDecoration(labelText: 'อีเมลส่วนตัว', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                );
                                if (constraints.maxWidth < 460) {
                                  return Column(children: [phoneField, const SizedBox(height: 10), emailField]);
                                }
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: phoneField),
                                    const SizedBox(width: 8),
                                    Expanded(child: emailField),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),

                            TextField(
                              controller: registeredAddressCtrl,
                              minLines: 2,
                              maxLines: null,
                              decoration: const InputDecoration(labelText: 'ที่อยู่ตามทะเบียนบ้าน *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                              onChanged: (val) {
                                if (isSameAddress) {
                                  setDialogState(() => contactAddressCtrl.text = val);
                                }
                              },
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Checkbox(
                                  value: isSameAddress,
                                  activeColor: const Color(0xFF1B5E20),
                                  onChanged: (val) {
                                    setDialogState(() {
                                      isSameAddress = val ?? false;
                                      if (isSameAddress) contactAddressCtrl.text = registeredAddressCtrl.text;
                                    });
                                  },
                                ),
                                const Text('ใช้ที่อยู่เดียวกับทะเบียนบ้าน', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            TextField(
                              controller: contactAddressCtrl,
                              readOnly: isSameAddress,
                              minLines: 2,
                              maxLines: null,
                              decoration: InputDecoration(
                                labelText: 'ที่อยู่ปัจจุบันที่ติดต่อได้ *',
                                border: const OutlineInputBorder(),
                                filled: isSameAddress,
                                fillColor: isSameAddress ? const Color(0xFFF1F5F9) : null,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                            ),
                            const Divider(height: 28),

                            const Text('4. ข้อมูลการบรรจุ อายุงาน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 12),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final workBtn = OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(double.infinity, 48),
                                    side: const BorderSide(color: Color(0xFF1B5E20)),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: const Icon(Icons.work_history_outlined, size: 18, color: Color(0xFF1B5E20)),
                                  label: Text(
                                    selectedWorkStartDate == null
                                        ? 'เลือกวันที่เริ่มปฏิบัติงาน (วันบรรจุ)'
                                        : 'เริ่มงาน: ${selectedWorkStartDate!.day}/${selectedWorkStartDate!.month}/${selectedWorkStartDate!.year + 543}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B5E20)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onPressed: pickWorkStartDate,
                                );
                                final workBox = Container(
                                  width: double.infinity,
                                  height: 48,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(border: Border.all(color: Colors.teal.shade200), borderRadius: BorderRadius.circular(8), color: Colors.teal.shade50.withValues(alpha: 0.5)),
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'อายุงาน: $calculatedWorkYears ปี $calculatedWorkMonths เดือน',
                                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal.shade900),
                                  ),
                                );
                                if (constraints.maxWidth < 460) {
                                  return Column(children: [workBtn, const SizedBox(height: 8), workBox]);
                                }
                                return Row(
                                  children: [
                                    Expanded(flex: 3, child: workBtn),
                                    const SizedBox(width: 8),
                                    Expanded(flex: 2, child: workBox),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),

                            DropdownButtonFormField<String>(
                              value: kTypeOptions.contains(type) ? type : kTypeOptions.first,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'ประเภทบุคลากร *',
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                              items: kTypeOptions.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                              onChanged: (val) {
                                if (val != null) setDialogState(() => type = val);
                              },
                            ),
                            if (type == 'พนักงานประจำมหาวิทยาลัย' || type == 'พนักงานอัตราจ้าง') ...[
                              const SizedBox(height: 10),
                              DropdownButtonFormField<String>(
                                value: kContractBudgetSources.contains(contractBudgetSource) ? contractBudgetSource : kContractBudgetSources.first,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'แหล่งงบประมาณ (งบแผ่นดิน / งบรายได้) *',
                                  border: OutlineInputBorder(),
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                ),
                                items: kContractBudgetSources.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                                onChanged: (val) {
                                  if (val != null) setDialogState(() => contractBudgetSource = val);
                                },
                              ),
                            ],
                            const SizedBox(height: 10),

                            DropdownButtonFormField<String>(
                              value: kFacultyDepartments.contains(department) ? department : kFacultyDepartments.first,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'สาขาวิชา (คณะศิลปศาสตร์และวิทยาศาสตร์) *',
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                              items: kFacultyDepartments.map((dept) => DropdownMenuItem(value: dept, child: Text(dept, overflow: TextOverflow.ellipsis))).toList(),
                              onChanged: (val) {
                                if (val != null) setDialogState(() => department = val);
                              },
                            ),
                            const SizedBox(height: 10),

                            DropdownButtonFormField<String>(
                              value: kAcademicTrackOptions.contains(academicTrack) ? academicTrack : kAcademicTrackOptions.first,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'วิชาการ (สอน/สนับสนุน) *',
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                              items: kAcademicTrackOptions.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                              onChanged: (val) {
                                if (val != null) setDialogState(() => academicTrack = val);
                              },
                            ),
                            const SizedBox(height: 10),

                            TextFormField(
                              initialValue: faculty,
                              readOnly: true,
                              decoration: const InputDecoration(
                                labelText: 'สังกัด (ล็อกโดยระบบ)',
                                border: OutlineInputBorder(),
                                filled: true,
                                fillColor: Color(0xFFF5F5F5),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(onPressed: isSaving ? null : () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
                        const SizedBox(width: 10),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F172A), foregroundColor: Colors.white, minimumSize: const Size(150, 46)),
                          icon: isSaving 
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.save, size: 18),
                          label: Text(isSaving ? 'กำลังบันทึก...' : 'บันทึกข้อมูลทั้งหมด'),
                          onPressed: isSaving ? null : () async {
                            final oldId = user['id'];
                            final newId = employeeIdCtrl.text.trim();

                            if (newId.isEmpty) {
                              showAppSnackBar(context, message: 'กรุณากรอกรหัสพนักงาน', isError: true);
                              return;
                            }

                            setDialogState(() => isSaving = true);
                            try {
                              final regAddr = registeredAddressCtrl.text.trim();
                              final contactAddr = isSameAddress ? regAddr : contactAddressCtrl.text.trim();

                              final String? workStartIso = selectedWorkStartDate == null
                                  ? null
                                  : '${selectedWorkStartDate!.year.toString().padLeft(4, '0')}-${selectedWorkStartDate!.month.toString().padLeft(2, '0')}-${selectedWorkStartDate!.day.toString().padLeft(2, '0')}';

                              final bool isUniversityStaff = type == 'พนักงานประจำมหาวิทยาลัย';
                              final bool isContractStaff = type == 'พนักงานอัตราจ้าง';
                              final String savedType = (isUniversityStaff || isContractStaff) ? '$type ($contractBudgetSource)' : type;
                              final String positionStr = selectedPositions.join(', ');

                              final updatePayload = {
                                'id': newId,
                                'title': title,
                                'title_en': titleEn,
                                'first_name': firstNameCtrl.text.trim(),
                                'last_name': lastNameCtrl.text.trim(),
                                'first_name_en': firstNameEnCtrl.text.trim(),
                                'last_name_en': lastNameEnCtrl.text.trim(),
                                'nationality': nationality,
                                'id_card_or_passport': idCardOrPassportCtrl.text.trim(),
                                'birth_date': birthDateStr,
                                'age': ageStr,
                                if (workStartIso != null) 'work_start_date': workStartIso,
                                'work_years': calculatedWorkYears,
                                'work_months': calculatedWorkMonths,
                                'phone': phoneCtrl.text.trim(),
                                'email': emailCtrl.text.trim(),
                                'address': regAddr,
                                'registered_address': regAddr,
                                'contact_address': contactAddr,
                                'position': positionStr,
                                'positions': selectedPositions,
                                'faculty': faculty,
                                'department': department,
                                'type': savedType,
                                'academic_track': academicTrack,
                                'profile_image1_url': img1Url,
                                'profile_image2_url': img2Url,
                                'contract_file_url': contractUrl,
                                'contract_file_name': contractName,
                                'cv_file_url': cvUrl,
                                'cv_file_name': cvName,
                              };

                              if (newId != oldId) {
                                await supabase.from('profiles').upsert(updatePayload);
                                await supabase.from('leave_stats').update({'user_id': newId}).eq('user_id', oldId);
                                await supabase.from('leave_requests').update({'user_id': newId}).eq('user_id', oldId);
                                await supabase.from('profiles').delete().eq('id', oldId);
                              } else {
                                await supabase.from('profiles').update(updatePayload).eq('id', oldId);
                              }

                              if (!dialogCtx.mounted) return;
                              Navigator.pop(ctx);
                              if (!mounted) return;
                              showAppSnackBar(context, message: 'บันทึกข้อมูลและอัปเดตเอกสารบุคลากรสำเร็จ');
                              _loadMasterData(silent: true);
                            } catch (e) {
                              setDialogState(() => isSaving = false);
                              if (!mounted) return;
                              showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการบันทึก: $e', isError: true);
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _editLeaveQuotaDialog(Map<String, dynamic> user) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator()),
    );

    Map<String, dynamic> leaveData = {};
    try {
      final res = await supabase.from('leave_stats').select().eq('user_id', user['id']).maybeSingle();
      if (res != null) {
        leaveData = Map<String, dynamic>.from(res);
      }
    } catch (e) {
      debugPrint('Error fetching leave_stats: $e');
    }

    if (!mounted) return;
    Navigator.pop(context);

    final userWorkStart = user['work_start_date'] ?? user['workStartDate'];
    final int userWorkYears = int.tryParse((user['work_years'] ?? user['workYears'] ?? 0).toString()) ?? 0;
    final int userWorkMonths = int.tryParse((user['work_months'] ?? user['workMonths'] ?? 0).toString()) ?? 0;
    final ent = calculateVacationEntitlement(
      workStartDate: userWorkStart,
      workYears: userWorkYears,
      workMonths: userWorkMonths,
    );
    final int defaultQuota = ent['quota'] ?? 10;
    final int maxAllowedTotal = ent['maxTotal'] ?? 20;
    final String serviceDurationText = formatWorkDurationText(
      workStartDate: userWorkStart,
      workYears: userWorkYears,
      workMonths: userWorkMonths,
    );

    int sickDays = int.tryParse('${leaveData['sick_days'] ?? 0}') ?? 0;
    int personalDays = int.tryParse('${leaveData['personal_days'] ?? 0}') ?? 0;
    int vacationAccum = int.tryParse('${leaveData['vacation_accumulated'] ?? 0}') ?? 0;
    int vacationQuota = int.tryParse('${leaveData['vacation_quota'] ?? defaultQuota}') ?? defaultQuota;
    int vacationUsed = int.tryParse('${leaveData['vacation_used'] ?? 0}') ?? 0;

    final sickDaysCtrl = TextEditingController(text: '$sickDays');
    final personalDaysCtrl = TextEditingController(text: '$personalDays');
    final vacationAccumCtrl = TextEditingController(text: '$vacationAccum');
    final vacationQuotaCtrl = TextEditingController(text: '$vacationQuota');
    final vacationUsedCtrl = TextEditingController(text: '$vacationUsed');

    bool isSubmitting = false;

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          int curAccum = int.tryParse(vacationAccumCtrl.text) ?? 0;
          int curQuota = int.tryParse(vacationQuotaCtrl.text) ?? 0;
          int curUsed = int.tryParse(vacationUsedCtrl.text) ?? 0;
          int totalEntitled = (curAccum + curQuota).clamp(0, maxAllowedTotal);
          int remaining = (totalEntitled - curUsed).clamp(0, 999);

          Widget buildStepperRow({
            required String title,
            required String subtitle,
            required TextEditingController controller,
            required Color color,
          }) {
            return Container(
              margin: const EdgeInsets.symmetric(vertical: 5),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 4, offset: const Offset(0, 1)),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 2),
                        Text(subtitle, style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
                      ],
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: color.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.remove, color: color, size: 18),
                          visualDensity: VisualDensity.compact,
                          splashRadius: 18,
                          onPressed: () {
                            int val = int.tryParse(controller.text) ?? 0;
                            if (val > 0) {
                              val--;
                              controller.text = '$val';
                              setDialogState(() {});
                            }
                          },
                        ),
                        SizedBox(
                          width: 44,
                          child: TextField(
                            controller: controller,
                            textAlign: TextAlign.center,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: const InputDecoration(border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero),
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: color),
                            onChanged: (text) => setDialogState(() {}),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.add, color: color, size: 18),
                          visualDensity: VisualDensity.compact,
                          splashRadius: 18,
                          onPressed: () {
                            int val = int.tryParse(controller.text) ?? 0;
                            val++;
                            controller.text = '$val';
                            setDialogState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: const Color(0xFF1B5E20).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                  child: const Icon(Icons.tune, color: Color(0xFF1B5E20), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'จัดการวันลา: ${user['first_name']} ${user['last_name']}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text('รหัส: ${user['id']} • อายุงาน: $serviceDurationText (สะสมรวมไม่เกิน $maxAllowedTotal วัน)', style: TextStyle(fontSize: 11.5, color: Colors.teal.shade800, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1B5E20).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF1B5E20).withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              const Text('ยกยอดมา', style: TextStyle(fontSize: 11, color: Colors.black54)),
                              const SizedBox(height: 2),
                              Text('$curAccum วัน', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Colors.teal)),
                            ],
                          ),
                          Container(width: 1, height: 26, color: Colors.grey.shade300),
                          Column(
                            children: [
                              const Text('โควตาปีนี้', style: TextStyle(fontSize: 11, color: Colors.black54)),
                              const SizedBox(height: 2),
                              Text('$curQuota วัน', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Colors.teal)),
                            ],
                          ),
                          Container(width: 1, height: 26, color: Colors.grey.shade300),
                          Column(
                            children: [
                              const Text('ใช้ไปแล้ว', style: TextStyle(fontSize: 11, color: Colors.black54)),
                              const SizedBox(height: 2),
                              Text('$curUsed วัน', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Colors.orange)),
                            ],
                          ),
                          Container(width: 1, height: 26, color: Colors.grey.shade300),
                          Column(
                            children: [
                              const Text('คงเหลือสุทธิ', style: TextStyle(fontSize: 11, color: Colors.black54)),
                              const SizedBox(height: 2),
                              Text('$remaining วัน', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5, color: Color(0xFF1B5E20))),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    buildStepperRow(
                      title: 'วันลาพักผ่อนสะสม (ยกยอดมาจากปีก่อน)',
                      subtitle: 'วันลาพักผ่อนที่เหลือยกยอดมาจากปีที่แล้ว',
                      controller: vacationAccumCtrl,
                      color: Colors.teal.shade700,
                    ),
                    buildStepperRow(
                      title: 'โควตาลาพักผ่อนประจำปีนี้',
                      subtitle: 'สิทธิ์วันลาพักผ่อนที่ได้รับประจำปี (ค่าเริ่มต้น 10 วัน)',
                      controller: vacationQuotaCtrl,
                      color: Colors.teal,
                    ),
                    buildStepperRow(
                      title: 'ลาพักผ่อนใช้ไปแล้ว',
                      subtitle: 'จำนวนวันที่เคยอนุมัติลาพักผ่อนไปแล้วในปีนี้',
                      controller: vacationUsedCtrl,
                      color: Colors.teal.shade900,
                    ),
                    buildStepperRow(
                      title: 'ลาป่วยสะสม',
                      subtitle: 'จำนวนวันที่เคยใช้ลาป่วยไปแล้ว',
                      controller: sickDaysCtrl,
                      color: Colors.orange.shade800,
                    ),
                    buildStepperRow(
                      title: 'ลากิจส่วนตัวสะสม',
                      subtitle: 'จำนวนวันที่เคยใช้ลากิจไปแล้ว',
                      controller: personalDaysCtrl,
                      color: Colors.blue.shade800,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: isSubmitting ? null : () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1B5E20),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: isSubmitting
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check, size: 16),
                label: Text(isSubmitting ? 'กำลังบันทึก...' : 'บันทึกโควตา'),
                onPressed: isSubmitting ? null : () async {
                  setDialogState(() => isSubmitting = true);
                  final newSick = int.tryParse(sickDaysCtrl.text) ?? 0;
                  final newPersonal = int.tryParse(personalDaysCtrl.text) ?? 0;
                  final newAccum = int.tryParse(vacationAccumCtrl.text) ?? 0;
                  final newQuota = int.tryParse(vacationQuotaCtrl.text) ?? 10;
                  final newUsed = int.tryParse(vacationUsedCtrl.text) ?? 0;

                  try {
                    await supabase.from('leave_stats').upsert({
                      'user_id': user['id'],
                      'sick_days': newSick,
                      'personal_days': newPersonal,
                      'vacation_accumulated': newAccum,
                      'vacation_quota': newQuota,
                      'vacation_used': newUsed,
                    });

                    if (user['id'] == appUserData['employeeId']) {
                      appLeaveStats['sick_days'] = newSick;
                      appLeaveStats['personal_days'] = newPersonal;
                      appLeaveStats['vacation_accumulated'] = newAccum;
                      appLeaveStats['vacation_quota'] = newQuota;
                      appLeaveStats['vacation_used'] = newUsed;
                    }

                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      showAppSnackBar(context, message: 'ปรับปรุงข้อมูลโควตาวันลาของ ${user['first_name']} สำเร็จ');
                      _loadMasterData(silent: true);
                    }
                  } catch (e) {
                    setDialogState(() => isSubmitting = false);
                    if (mounted) {
                      showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการบันทึกโควตา: $e', isError: true);
                    }
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _resetAnnualLeaveQuota() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('ยืนยันคำนวณและรีเซ็ตโควตาวันลาประจำปี (01 ต.ค.)'),
        content: const Text(
          'ระบบจะคำนวณโควตาวันลาพักผ่อนประจำปีใหม่ตามอายุงานของบุคลากรแต่ละท่าน:\n'
          '• อายุงานน้อยกว่า 10 ปี: ได้โควตา 10 วัน (รวมวันลาสะสมไม่เกิน 20 วัน)\n'
          '• อายุงานตั้งแต่ 10 ปีขึ้นไป: ได้โควตา 20 วัน (รวมวันลาสะสมไม่เกิน 30 วัน)\n'
          'พร้อมยกยอดวันลาคงเหลือมาสะสมตามเพดานและล้างยอดที่ใช้ไปเป็น 0 วัน คุณต้องการดำเนินการหรือไม่?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ยืนยันรีเซ็ตประจำปี', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      for (final u in allUsers) {
        final ent = calculateVacationEntitlement(
          workStartDate: u['work_start_date'] ?? u['workStartDate'],
          workYears: int.tryParse((u['work_years'] ?? u['workYears'] ?? 0).toString()) ?? 0,
          workMonths: int.tryParse((u['work_months'] ?? u['workMonths'] ?? 0).toString()) ?? 0,
        );
        final int newQuota = ent['quota'] ?? 10;
        final int maxTotal = ent['maxTotal'] ?? 20;

        int prevRemaining = 0;
        final rawStats = u['leave_stats'];
        Map<String, dynamic>? statsMap;
        if (rawStats is List && rawStats.isNotEmpty && rawStats.first is Map) {
          statsMap = Map<String, dynamic>.from(rawStats.first as Map);
        } else if (rawStats is Map) {
          statsMap = Map<String, dynamic>.from(rawStats);
        }

        if (statsMap != null) {
          final oldAccum = int.tryParse((statsMap['vacation_accumulated'] ?? 0).toString()) ?? 0;
          final oldQuota = int.tryParse((statsMap['vacation_quota'] ?? newQuota).toString()) ?? newQuota;
          final oldUsed = int.tryParse((statsMap['vacation_used'] ?? 0).toString()) ?? 0;
          prevRemaining = ((oldAccum + oldQuota) - oldUsed).clamp(0, maxTotal);
        }

        final int maxCarryOver = (maxTotal - newQuota).clamp(0, maxTotal);
        final int newAccum = prevRemaining.clamp(0, maxCarryOver);

        await supabase.from('leave_stats').upsert({
          'user_id': u['id'],
          'vacation_accumulated': newAccum,
          'vacation_quota': newQuota,
          'vacation_used': 0,
        });
      }
      if (mounted) {
        showAppSnackBar(context, message: 'รีเซ็ตและคำนวณโควตาวันลาประจำปีตามอายุงาน (10/20 วัน) สำเร็จ');
        _loadMasterData(silent: true);
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการรีเซ็ต: $e', isError: true);
      }
    }
  }

  void _showUserSpecificHistoryDialog(Map<String, dynamic> user) {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final userReqs = allRequests.where((r) => r['user_id'] == user['id']).toList();

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ประวัติคำขอ: ${user['first_name']} ${user['last_name']}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5),
                      ),
                      const SizedBox(height: 2),
                      Text('รหัสพนักงาน: ${user['id']} • รวม ${userReqs.length} รายการ', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    ],
                  ),
                ),
                if (userReqs.isNotEmpty)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      side: BorderSide(color: Colors.red.shade200),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    icon: const Icon(Icons.delete_sweep, size: 17),
                    label: const Text('ลบประวัติทั้งหมดของคนนี้', style: TextStyle(fontSize: 12)),
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('ยืนยันลบประวัติทั้งหมด'),
                          content: Text('คุณต้องการลบประวัติคำขอทั้งหมด (${userReqs.length} รายการ) ของ ${user['first_name']} หรือไม่? (จะทำการคืนสถานะและโควตาวันลาทั้งหมด)'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('ยืนยันลบทั้งหมด'),
                            ),
                          ],
                        ),
                      );

                      if (confirm == true) {
                        for (final r in userReqs) {
                          await _deleteRequestWithRollback(r, refreshMaster: false);
                        }
                        await _loadMasterData(silent: true);
                        setDialogState(() {});
                        if (mounted) showAppSnackBar(context, message: 'ลบประวัติคำขอทั้งหมดของ ${user['first_name']} เรียบร้อย');
                      }
                    },
                  ),
              ],
            ),
            content: SizedBox(
              width: 740,
              height: 460,
              child: userReqs.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.history_edu, size: 48, color: Colors.grey.shade300),
                          const SizedBox(height: 10),
                          Text('ไม่มีประวัติการยื่นคำร้องของบุคลากรท่านนี้', style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: userReqs.length,
                      itemBuilder: (context, idx) {
                        final item = userReqs[idx];
                        final category = item['category'] ?? 'คำร้อง';
                        final status = item['status'] ?? '';
                        final isApproved = status.toString().contains('อนุมัติ');
                        final isPending = status == 'กำลังดำเนินการ';

                        Color catColor = Colors.teal;
                        IconData catIcon = Icons.beach_access_outlined;
                        if (category == 'ลาป่วย') {
                          catColor = Colors.orange.shade800;
                          catIcon = Icons.sick_outlined;
                        } else if (category == 'ลากิจส่วนตัว') {
                          catColor = Colors.blue.shade800;
                          catIcon = Icons.assignment_outlined;
                        } else if (item['is_trip'] == true || category.toString().contains('ราชการ')) {
                          catColor = Colors.indigo;
                          catIcon = Icons.flight_takeoff;
                        }

                        final isDeletingThis = processingReqId == item['id'];

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                            boxShadow: [
                              BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 4, offset: const Offset(0, 1)),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: catColor.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: catColor.withValues(alpha: 0.3)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(catIcon, size: 14, color: catColor),
                                        const SizedBox(width: 5),
                                        Text(category, style: TextStyle(color: catColor, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isApproved
                                          ? Colors.green.shade50
                                          : (isPending ? Colors.amber.shade50 : Colors.red.shade50),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isApproved
                                            ? Colors.green.shade300
                                            : (isPending ? Colors.amber.shade300 : Colors.red.shade300),
                                      ),
                                    ),
                                    child: Text(
                                      status,
                                      style: TextStyle(
                                        color: isApproved
                                            ? Colors.green.shade900
                                            : (isPending ? Colors.amber.shade900 : Colors.red.shade900),
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    'รวม ${item['days']} วัน',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Icon(Icons.calendar_month, size: 15, color: Colors.grey.shade500),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${item['start_date']} ถึง ${item['end_date']}',
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                              if ((item['reason'] ?? '').toString().isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(Icons.notes_rounded, size: 15, color: Colors.grey.shade500),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'เหตุผล: ${item['reason']}',
                                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const Divider(height: 18),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit_note, color: Colors.blue, size: 20),
                                    tooltip: 'แก้ไขรายละเอียดคำขอ',
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      _showEditRequestDialog(item);
                                    },
                                  ),
                                  const SizedBox(width: 4),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF1B5E20),
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                    ),
                                    icon: const Icon(Icons.picture_as_pdf, size: 14),
                                    label: const Text('ดูเอกสาร PDF', style: TextStyle(fontSize: 11.5)),
                                    onPressed: () => _openAdminPdfPreview(item),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red,
                                      side: BorderSide(color: Colors.red.shade200),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                    ),
                                    icon: isDeletingThis
                                        ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.red))
                                        : const Icon(Icons.delete_outline, size: 15),
                                    label: Text(isDeletingThis ? 'กำลังลบ...' : 'ลบคำขอนี้', style: const TextStyle(fontSize: 11.5)),
                                    onPressed: isDeletingThis
                                        ? null
                                        : () async {
                                            setDialogState(() => processingReqId = item['id']);
                                            await _deleteRequestWithRollback(item, refreshMaster: true);
                                            setDialogState(() => processingReqId = null);
                                          },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด', style: TextStyle(color: Colors.grey))),
            ],
          );
        },
      ),
    );
  }

  Future<void> _updateUserRole(String userId, String newRole) async {
    final targetUser = allUsers.firstWhere((u) => u['id'] == userId, orElse: () => {});
    final currentRole = (targetUser['role'] ?? '').toString().trim();

    if (currentRole == 'admin' && newRole != 'admin') {
      final activeAdminCount = allUsers.where((u) => (u['role'] ?? '').toString().trim() == 'admin' && u['is_active'] != false).length;
      if (activeAdminCount <= 1) {
        showAppSnackBar(
          context,
          message: 'ไม่สามารถเปลี่ยนสิทธิ์ได้: ระบบต้องมีผู้ดูแลระบบ (admin) ที่ใช้งานอยู่อย่างน้อย 1 คนเสมอ',
          isError: true,
        );
        setState(() {});
        return;
      }
    }

    setState(() => processingUserId = userId);
    try {
      await supabase.from('profiles').update({'role': newRole}).eq('id', userId);
      
      final idx = allUsers.indexWhere((u) => u['id'] == userId);
      if (idx != -1) {
        allUsers[idx]['role'] = newRole;
      }

      if (mounted) {
        showAppSnackBar(context, message: 'อัปเดต Role สำเร็จเป็น "$newRole"');
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, message: 'อัปเดต Role ล้มเหลว: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => processingUserId = null);
    }
  }

  Future<void> _toggleUserActiveStatus(Map<String, dynamic> u) async {
    final bool currentlyActive = u['is_active'] != false;
    final bool newActiveState = !currentlyActive;

    if (!newActiveState && (u['role'] ?? '').toString().trim() == 'admin') {
      final activeAdminCount = allUsers.where((usr) => (usr['role'] ?? '').toString().trim() == 'admin' && usr['is_active'] != false).length;
      if (activeAdminCount <= 1) {
        showAppSnackBar(
          context,
          message: 'ไม่สามารถระงับการใช้งานได้: ระบบต้องมีผู้ดูแลระบบ (admin) ที่ใช้งานอยู่อย่างน้อย 1 คนเสมอ',
          isError: true,
        );
        return;
      }
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              newActiveState ? Icons.check_circle_outline : Icons.block_rounded,
              color: newActiveState ? const Color(0xFF1B5E20) : Colors.orange.shade800,
            ),
            const SizedBox(width: 8),
            Text(newActiveState ? 'ยืนยันการเปิดใช้งานบัญชี' : 'ยืนยันการระงับการใช้งานบัญชี'),
          ],
        ),
        content: Text(
          newActiveState
              ? 'คุณต้องการเปิดใช้งานบัญชีของ ${u['first_name']} ${u['last_name']} อีกครั้งใช่หรือไม่?'
              : 'คุณต้องการระงับการใช้งานบัญชีของ ${u['first_name']} ${u['last_name']} ใช่หรือไม่?\n(ประวัติคำขอและเอกสารเดิมจะยังคงอยู่ในระบบครบถ้วน แต่ผู้ใช้นี้จะไม่สามารถเข้าสู่ระบบได้ชั่วคราว)',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: newActiveState ? const Color(0xFF1B5E20) : Colors.orange.shade800,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(newActiveState ? 'ยืนยันเปิดใช้งาน' : 'ยืนยันระงับการใช้งาน'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => processingUserId = u['id']);
    try {
      await supabase.from('profiles').update({'is_active': newActiveState}).eq('id', u['id']);
      u['is_active'] = newActiveState;
      if (mounted) {
        showAppSnackBar(
          context,
          message: newActiveState
              ? 'เปิดใช้งานบัญชีของ ${u['first_name']} เรียบร้อยแล้ว'
              : 'ระงับการใช้งานบัญชีของ ${u['first_name']} เรียบร้อยแล้ว',
        );
        _loadMasterData(silent: true);
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการเปลี่ยนสถานะบัญชี: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => processingUserId = null);
    }
  }

  Future<void> _forceApprove(String reqId) async {
    setState(() => processingReqId = reqId);
    try {
      await supabase.from('leave_requests').update({
        'current_stage': 4,
        'status': 'อนุมัติเรียบร้อย (Super Admin Force)',
      }).eq('id', reqId);
      
      if (mounted) {
        showAppSnackBar(context, message: 'สั่งอนุมัติคำขอเรียบร้อยแล้ว (ย้ายไปประวัติคำขอ)');
        _loadMasterData(silent: true);
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, message: 'เกิดข้อผิดพลาด: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => processingReqId = null);
    }
  }

  Future<void> _deleteRequestWithRollback(Map<String, dynamic> req, {bool refreshMaster = true}) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันการลบคำขอ'),
        content: Text(
          'คุณต้องการลบคำขอ "${req['category']}" ของ ${req['full_name']} ใช่หรือไม่?\n'
          'การลบคำขอนี้จะทำให้สถานะของบุคลากรกลับมาเป็น "ปกติ (ปฏิบัติงาน)" และหากเคยตัดวันลา จะคืนสถิติวันลาให้อัตโนมัติ',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ยืนยันลบและคืนสถานะ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => processingReqId = req['id']);
    try {
      final days = int.tryParse(req['days'].toString()) ?? 0;
      final userId = req['user_id'];

      if (req['status'].toString().contains('อนุมัติ') && userId != null) {
        final statsRes = await supabase.from('leave_stats').select().eq('user_id', userId).maybeSingle();
        if (statsRes != null) {
          if (req['is_vacation'] == true) {
            final used = (statsRes['vacation_used'] ?? 0) as int;
            await supabase.from('leave_stats').update({'vacation_used': (used - days).clamp(0, 999)}).eq('user_id', userId);
          } else if (req['category'] == 'ลาป่วย') {
            final cCount = (statsRes['sick_count'] ?? 0) as int;
            final cDays = (statsRes['sick_days'] ?? 0) as int;
            await supabase.from('leave_stats').update({
              'sick_count': (cCount - 1).clamp(0, 999),
              'sick_days': (cDays - days).clamp(0, 999),
            }).eq('user_id', userId);
          } else if (req['category'] == 'ลากิจส่วนตัว') {
            final pCount = (statsRes['personal_count'] ?? 0) as int;
            final pDays = (statsRes['personal_days'] ?? 0) as int;
            await supabase.from('leave_stats').update({
              'personal_count': (pCount - 1).clamp(0, 999),
              'personal_days': (pDays - days).clamp(0, 999),
            }).eq('user_id', userId);
          }
        }
      }

      await supabase.from('leave_requests').delete().eq('id', req['id']);
      if (mounted && refreshMaster) {
        showAppSnackBar(context, message: 'ลบคำขอและคืนสถานะบุคลากรเรียบร้อยแล้ว');
        _loadMasterData(silent: true);
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, message: 'เกิดข้อผิดพลาด: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => processingReqId = null);
    }
  }

  Widget _buildSummaryStatCard(String title, String count, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(radius: 18, backgroundColor: color.withValues(alpha: 0.12), child: Icon(icon, color: color, size: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: const TextStyle(fontSize: 11.5, color: Colors.grey, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis),
                Text(count, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: color), overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSimpleStat(String title, String val, Color color, {VoidCallback? onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        width: 140,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.15)),
        ),
        child: Column(
          children: [
            Text(title, style: const TextStyle(fontSize: 11.5, color: Colors.black87, fontWeight: FontWeight.w500), textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(val, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color)),
            if (onTap != null)
              const Text('(กดดูรายการ)', style: TextStyle(fontSize: 9.5, color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAdaptiveTabBar(bool isDesktop) {
    final tabsData = [
      (icon: Icons.insert_chart_outlined, fullLabel: 'สรุปสถิติระบบ (Statistics)', mobileLabel: 'สรุปสถิติ'),
      (icon: Icons.people_alt_outlined, fullLabel: 'จัดการบุคลากร (Personnel)', mobileLabel: 'จัดการบุคลากร'),
      (icon: Icons.pending_actions, fullLabel: 'จัดการคำขอรออนุมัติ (Pending)', mobileLabel: 'คำขอรออนุมัติ'),
      (icon: Icons.history_edu_outlined, fullLabel: 'ประวัติคำขอทั้งระบบ (All History)', mobileLabel: 'ประวัติคำขอ'),
    ];

    return PreferredSize(
      preferredSize: const Size.fromHeight(52),
      child: Container(
        color: const Color(0xFF0F172A),
        padding: EdgeInsets.symmetric(horizontal: isDesktop ? 16 : 8, vertical: 6),
        child: isDesktop
            ? Row(
                children: List.generate(tabsData.length, (idx) {
                  final item = tabsData[idx];
                  final isSelected = _currentTabIndex == idx;
                  return Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        _tabController.animateTo(idx);
                        setState(() => _currentTabIndex = idx);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? Colors.white.withValues(alpha: 0.12) : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border(
                            bottom: BorderSide(
                              color: isSelected ? Colors.tealAccent : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              item.icon,
                              size: 19,
                              color: isSelected ? Colors.tealAccent : Colors.blueGrey.shade200,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              item.fullLabel,
                              style: TextStyle(
                                color: isSelected ? Colors.white : Colors.blueGrey.shade200,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              )
            : Row(
                children: List.generate(tabsData.length, (idx) {
                  final item = tabsData[idx];
                  final isSelected = _currentTabIndex == idx;

                  if (isSelected) {
                    return Expanded(
                      flex: 3,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {},
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1B5E20),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.tealAccent.withValues(alpha: 0.6), width: 1.2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(item.icon, size: 18, color: Colors.tealAccent),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  item.mobileLabel,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  } else {
                    return Expanded(
                      flex: 1,
                      child: Tooltip(
                        message: item.mobileLabel,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () {
                            _tabController.animateTo(idx);
                            setState(() => _currentTabIndex = idx);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            alignment: Alignment.center,
                            child: Icon(
                              item.icon,
                              size: 20,
                              color: Colors.blueGrey.shade300,
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                }),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 800;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        elevation: 0,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_outlined, color: Colors.white, size: 24),
            SizedBox(width: 8),
            Text('Admin Console', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5, color: Colors.white)),
          ],
        ),
        backgroundColor: const Color(0xFF0F172A),
        actions: [
          if (isDesktop)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.person_outline, size: 18),
              label: const Text('มุมมองบุคลากร'),
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (context) => const MainDashboard(initialIndex: 0)));
              },
            )
          else
            IconButton(
              icon: const Icon(Icons.person_outline, color: Colors.white),
              tooltip: 'มุมมองบุคลากร',
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (context) => const MainDashboard(initialIndex: 0)));
              },
            ),
          IconButton(icon: const Icon(Icons.refresh, color: Colors.white), tooltip: 'รีเฟรชข้อมูล', onPressed: () => _loadMasterData(silent: false)),
          IconButton(
            icon: const Icon(Icons.power_settings_new, color: Colors.white),
            tooltip: 'ออกจากระบบ',
            onPressed: () async {
              await supabase.auth.signOut();
              if (context.mounted) {
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const MockLoginPage()));
              }
            },
          ),
        ],
        bottom: _buildAdaptiveTabBar(isDesktop),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildStatisticsTab(),
                _buildUserManagementTab(),
                _buildPendingRequestsTab(),
                _buildRequestHistoryTab(),
              ],
            ),
    );
  }

  Widget _buildUserManagementTab() {
    final filteredUsers = allUsers.where((u) {
      final q = userSearchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        final id = (u['id'] ?? '').toString().toLowerCase();
        final name = '${u['first_name']} ${u['last_name']}'.toLowerCase();
        if (!id.contains(q) && !name.contains(q)) return false;
      }

      if (selectedUserTypeFilter != 'ทั้งหมด') {
        String t = (u['type'] ?? '').toString().trim();
        if (t.contains('มหาวิทยาลัย') || t.contains('มหาลัย')) t = 'พนักงานประจำมหาวิทยาลัย';
        if (selectedUserTypeFilter == 'พนักงานอัตราจ้าง' && !t.contains('อัตราจ้าง')) return false;
        if (selectedUserTypeFilter != 'พนักงานอัตราจ้าง' && t != selectedUserTypeFilter) return false;
      }

      if (selectedAcademicTrackFilter != 'ทั้งหมด') {
        String a = (u['academic_track'] ?? u['academicTrack'] ?? '').toString().trim();
        if (selectedAcademicTrackFilter == 'อาจารย์ผู้สอน' && a.contains('สนับสนุน')) return false;
        if (selectedAcademicTrackFilter == 'อาจารย์สายสนับสนุน' && !a.contains('สนับสนุน')) return false;
      }

      if (selectedPositionFilter != 'ทั้งหมด') {
        final rawPos = (u['position'] ?? '').toString();
        final posList = (u['positions'] is List)
            ? (u['positions'] as List).map((e) => e.toString().trim()).toList()
            : rawPos.split(',').map((e) => e.trim()).toList();
        if (!posList.contains(selectedPositionFilter) && !rawPos.contains(selectedPositionFilter)) {
          return false;
        }
      }

      if (selectedRoleFilter != 'ทั้งหมด') {
        String r = (u['role'] ?? '').toString().trim();
        if (r == 'ประธานสาขา') r = 'ประธานสาขาวิชา';
        if (selectedRoleFilter != r) return false;
      }

      if (selectedBudgetFilter != 'ทั้งหมด') {
        String t = (u['type'] ?? '').toString().trim();
        final isIncome = t.contains('รายได้');
        if (selectedBudgetFilter == 'งบประมาณรายได้' && !isIncome) return false;
        if (selectedBudgetFilter == 'งบประมาณแผ่นดิน' && isIncome) return false;
      }

      if (selectedDepartmentFilter != 'ทั้งหมด') {
        String d = (u['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์').toString().trim();
        if (d != selectedDepartmentFilter) return false;
      }

      return true;
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 750;

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                elevation: 1.5,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('รายชื่อบุคลากร (${filteredUsers.length} ท่าน)', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
                          const Spacer(),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white, elevation: 0),
                            icon: const Icon(Icons.restart_alt, size: 16),
                            label: const Text('รีเซ็ตโควตาประจำปี (01 ต.ค.)'),
                            onPressed: _resetAnnualLeaveQuota,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 12),

                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: isMobile ? double.infinity : 240,
                            child: TextField(
                              decoration: InputDecoration(
                                hintText: 'ค้นหารหัสพนักงาน หรือชื่อ...',
                                prefixIcon: const Icon(Icons.search, size: 20),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onChanged: (val) => setState(() => userSearchQuery = val),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8), color: Colors.white),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: selectedUserTypeFilter,
                                items: const ['ทั้งหมด', 'ข้าราชการ', 'พนักงานประจำมหาวิทยาลัย', 'พนักงานอัตราจ้าง']
                                    .map((t) => DropdownMenuItem(value: t, child: Text('ประเภท: $t', style: const TextStyle(fontSize: 12.5))))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => selectedUserTypeFilter = val);
                                },
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8), color: Colors.white),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: selectedAcademicTrackFilter,
                                items: const ['ทั้งหมด', 'อาจารย์ผู้สอน', 'อาจารย์สายสนับสนุน']
                                    .map((t) => DropdownMenuItem(value: t, child: Text('สายงาน: $t', style: const TextStyle(fontSize: 12.5))))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => selectedAcademicTrackFilter = val);
                                },
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8), color: Colors.white),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: selectedPositionFilter,
                                items: ['ทั้งหมด', ...kPositionOptions]
                                    .map((p) => DropdownMenuItem(value: p, child: Text('ตำแหน่ง: $p', style: const TextStyle(fontSize: 12.5))))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => selectedPositionFilter = val);
                                },
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8), color: Colors.white),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: selectedRoleFilter,
                                items: ['ทั้งหมด', ...kSortedRoles]
                                    .map((r) => DropdownMenuItem(value: r, child: Text('Role: $r', style: const TextStyle(fontSize: 12.5))))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => selectedRoleFilter = val);
                                },
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8), color: Colors.white),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: selectedBudgetFilter,
                                items: const ['ทั้งหมด', 'งบประมาณแผ่นดิน', 'งบประมาณรายได้']
                                    .map((b) => DropdownMenuItem(value: b, child: Text('งบประมาณ: $b', style: const TextStyle(fontSize: 12.5))))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => selectedBudgetFilter = val);
                                },
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8), color: Colors.white),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: selectedDepartmentFilter,
                                items: ['ทั้งหมด', ...kFacultyDepartments]
                                    .map((d) => DropdownMenuItem(value: d, child: Text('สาขา: $d', style: const TextStyle(fontSize: 12.5))))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => selectedDepartmentFilter = val);
                                },
                              ),
                            ),
                          ),
                          if (userSearchQuery.isNotEmpty || selectedUserTypeFilter != 'ทั้งหมด' || selectedAcademicTrackFilter != 'ทั้งหมด' || selectedPositionFilter != 'ทั้งหมด' || selectedRoleFilter != 'ทั้งหมด' || selectedBudgetFilter != 'ทั้งหมด' || selectedDepartmentFilter != 'ทั้งหมด')
                            TextButton.icon(
                              icon: const Icon(Icons.clear_all, size: 16, color: Colors.red),
                              label: const Text('ล้างตัวกรอง', style: TextStyle(color: Colors.red, fontSize: 12)),
                              onPressed: () {
                                setState(() {
                                  userSearchQuery = '';
                                  selectedUserTypeFilter = 'ทั้งหมด';
                                  selectedAcademicTrackFilter = 'ทั้งหมด';
                                  selectedPositionFilter = 'ทั้งหมด';
                                  selectedRoleFilter = 'ทั้งหมด';
                                  selectedBudgetFilter = 'ทั้งหมด';
                                  selectedDepartmentFilter = 'ทั้งหมด';
                                });
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              if (isMobile)
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredUsers.length,
                  itemBuilder: (context, idx) {
                    final u = filteredUsers[idx];
                    return Card(
                      elevation: 1,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: Colors.blueGrey.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.blueGrey.shade200)),
                                  child: Text('รหัส: ${u['id']}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blueGrey.shade800)),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: _buildUserLiveStatusBadge(u)),
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert, color: Colors.blueGrey),
                                  tooltip: 'เครื่องมือจัดการ',
                                  onSelected: (val) async {
                                    if (val == 'edit') {
                                      _editUserProfileDialog(u);
                                    } else if (val == 'quota') {
                                      _editLeaveQuotaDialog(u);
                                    } else if (val == 'history') {
                                      _showUserSpecificHistoryDialog(u);
                                    } else if (val == 'toggle_active') {
                                      await _toggleUserActiveStatus(u);
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    const PopupMenuItem(
                                      value: 'edit',
                                      child: Row(
                                        children: [
                                          Icon(Icons.edit_outlined, color: Colors.blueAccent, size: 18),
                                          SizedBox(width: 8),
                                          Text('แก้ไขข้อมูล & อัปโหลดเอกสาร'),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'quota',
                                      child: Row(
                                        children: [
                                          Icon(Icons.event_note, color: Colors.teal, size: 18),
                                          SizedBox(width: 8),
                                          Text('ปรับปรุงโควตาวันลา'),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'history',
                                      child: Row(
                                        children: [
                                          Icon(Icons.history, color: Colors.indigo, size: 18),
                                          SizedBox(width: 8),
                                          Text('ดูประวัติคำขอของคนนี้'),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuDivider(),
                                    PopupMenuItem(
                                      value: 'toggle_active',
                                      child: Row(
                                        children: [
                                          Icon(
                                            u['is_active'] == false ? Icons.restore_rounded : Icons.block_rounded,
                                            color: u['is_active'] == false ? const Color(0xFF1B5E20) : Colors.orange.shade800,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            u['is_active'] == false ? 'เปิดใช้งานอีกครั้ง' : 'ระงับการใช้งาน',
                                            style: TextStyle(
                                              color: u['is_active'] == false ? const Color(0xFF1B5E20) : Colors.orange.shade800,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('${u['title']} ${u['first_name']} ${u['last_name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0F172A))),
                            Text('${u['email']}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                            const SizedBox(height: 6),
                            Text('${u['position']} (${u['academic_track'] ?? 'สอน'}) • ${u['faculty']}', style: const TextStyle(fontSize: 12.5, color: Color(0xFF1B5E20), fontWeight: FontWeight.w500)),
                            const Divider(height: 18),
                            Row(
                              children: [
                                const Text('สิทธิ์ (Role):', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(6)),
                                    child: processingUserId == u['id']
                                        ? const Center(child: Padding(padding: EdgeInsets.all(4), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1B5E20)))))
                                        : DropdownButton<String>(
                                            value: kSortedRoles.contains(u['role'])
                                                ? u['role']
                                                : 'อาจารย์',
                                            isExpanded: true,
                                            underline: const SizedBox(),
                                            items: kSortedRoles
                                                .map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 12.5))))
                                                .toList(),
                                            onChanged: (val) {
                                              if (val != null) _updateUserRole(u['id'], val);
                                            },
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                )
              else
                Card(
                  elevation: 1.5,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Table(
                      border: TableBorder.all(color: Colors.grey.shade200, width: 1),
                      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                      columnWidths: const {
                        0: FlexColumnWidth(1.2),
                        1: FlexColumnWidth(2.2),
                        2: FlexColumnWidth(2.0),
                        3: FlexColumnWidth(1.7),
                        4: FlexColumnWidth(1.3),
                        5: FlexColumnWidth(0.7),
                      },
                      children: [
                        TableRow(
                          decoration: const BoxDecoration(color: Color(0xFFF5F5F5)),
                          children: const [
                            Padding(padding: EdgeInsets.all(10), child: Text('รหัสพนักงาน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('ชื่อ-นามสกุล / อีเมล', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('ตำแหน่ง / สังกัด / สายงาน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('สถานะปัจจุบัน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('Role สิทธิ์', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('จัดการ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13), textAlign: TextAlign.center)),
                          ],
                        ),
                        for (final u in filteredUsers)
                          TableRow(
                            children: [
                              Padding(padding: const EdgeInsets.all(10), child: Text('${u['id']}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                              Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${u['title']} ${u['first_name']} ${u['last_name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                    Text('${u['email']}', style: const TextStyle(color: Colors.grey, fontSize: 11.5)),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(10),
                                child: Text('${u['position']} (${u['academic_track'] ?? 'สอน'})\n${u['faculty']}', style: const TextStyle(fontSize: 12, color: Colors.black87)),
                              ),
                              Padding(padding: const EdgeInsets.all(8), child: _buildUserLiveStatusBadge(u)),
                              Padding(
                                padding: const EdgeInsets.all(6),
                                child: processingUserId == u['id']
                                    ? const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1B5E20))))
                                    : DropdownButton<String>(
                                        value: kSortedRoles.contains(u['role'])
                                            ? u['role']
                                            : 'อาจารย์',
                                        isExpanded: true,
                                        underline: const SizedBox(),
                                        items: kSortedRoles
                                            .map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 12.5))))
                                            .toList(),
                                        onChanged: (val) {
                                          if (val != null) _updateUserRole(u['id'], val);
                                        },
                                      ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(4),
                                child: Center(
                                  child: PopupMenuButton<String>(
                                    icon: const Icon(Icons.more_vert, color: Colors.blueGrey),
                                    tooltip: 'เครื่องมือจัดการ',
                                    onSelected: (val) async {
                                      if (val == 'edit') {
                                        _editUserProfileDialog(u);
                                      } else if (val == 'quota') {
                                        _editLeaveQuotaDialog(u);
                                      } else if (val == 'history') {
                                        _showUserSpecificHistoryDialog(u);
                                      } else if (val == 'toggle_active') {
                                        await _toggleUserActiveStatus(u);
                                      }
                                    },
                                    itemBuilder: (context) => [
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: Row(
                                          children: [
                                            Icon(Icons.edit_outlined, color: Colors.blueAccent, size: 18),
                                            SizedBox(width: 8),
                                            Text('แก้ไขข้อมูล & อัปโหลดเอกสาร'),
                                          ],
                                        ),
                                      ),
                                      const PopupMenuItem(
                                        value: 'quota',
                                        child: Row(
                                          children: [
                                            Icon(Icons.event_note, color: Colors.teal, size: 18),
                                            SizedBox(width: 8),
                                            Text('ปรับปรุงโควตาวันลา'),
                                          ],
                                        ),
                                      ),
                                      const PopupMenuItem(
                                        value: 'history',
                                        child: Row(
                                          children: [
                                            Icon(Icons.history, color: Colors.indigo, size: 18),
                                            SizedBox(width: 8),
                                            Text('ดูประวัติคำขอของคนนี้'),
                                          ],
                                        ),
                                      ),
                                      const PopupMenuDivider(),
                                      PopupMenuItem(
                                        value: 'toggle_active',
                                        child: Row(
                                          children: [
                                            Icon(
                                              u['is_active'] == false ? Icons.restore_rounded : Icons.block_rounded,
                                              color: u['is_active'] == false ? const Color(0xFF1B5E20) : Colors.orange.shade800,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              u['is_active'] == false ? 'เปิดใช้งานอีกครั้ง' : 'ระงับการใช้งาน',
                                              style: TextStyle(
                                                color: u['is_active'] == false ? const Color(0xFF1B5E20) : Colors.orange.shade800,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPendingRequestsTab() {
    final pendingReqs = allRequests.where((r) {
      if (r['status'] != 'กำลังดำเนินการ') return false;
      if (!_filterRequestByTime(r, selectedPendingTimeFilter, customStart: customPendingStartDate, customEnd: customPendingEndDate)) return false;
      final q = pendingSearchQuery.trim().toLowerCase();
      if (q.isEmpty) return true;
      final uId = (r['user_id'] ?? '').toString().toLowerCase();
      final name = (r['full_name'] ?? '').toString().toLowerCase();
      return uId.contains(q) || name.contains(q);
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 750;

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                elevation: 1.5,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      isMobile
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('คำขอที่รอการพิจารณาอนุมัติ (${pendingReqs.length} รายการ)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 10),
                                TextField(
                                  decoration: InputDecoration(
                                    hintText: 'ค้นหาด้วยรหัสพนักงาน หรือชื่อ...',
                                    prefixIcon: const Icon(Icons.search, size: 20),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  onChanged: (val) => setState(() => pendingSearchQuery = val),
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Text('คำขอที่รอการพิจารณาอนุมัติ (${pendingReqs.length} รายการ)', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                                const Spacer(),
                                SizedBox(
                                  width: 280,
                                  child: TextField(
                                    decoration: InputDecoration(
                                      hintText: 'ค้นหาด้วยรหัสพนักงาน หรือชื่อ...',
                                      prefixIcon: const Icon(Icons.search, size: 20),
                                      isDense: true,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    onChanged: (val) => setState(() => pendingSearchQuery = val),
                                  ),
                                ),
                              ],
                            ),
                      const SizedBox(height: 12),
                      _buildTimeFilterBar(
                        currentValue: selectedPendingTimeFilter,
                        onChanged: (val) => setState(() => selectedPendingTimeFilter = val),
                        customStart: customPendingStartDate,
                        customEnd: customPendingEndDate,
                        onCustomDatePicked: (start, end) {
                          setState(() {
                            customPendingStartDate = start;
                            customPendingEndDate = end;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              if (pendingReqs.isEmpty)
                Card(
                  elevation: 1.5,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: Text('ไม่มีรายการคำขอที่รอดำเนินการ (ได้รับการพิจารณาครบทั้งหมดแล้ว)', style: TextStyle(color: Colors.grey, fontSize: 14))),
                  ),
                )
              else if (isMobile)
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: pendingReqs.length,
                  itemBuilder: (context, idx) {
                    final r = pendingReqs[idx];
                    return Card(
                      elevation: 1,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: Colors.blueGrey.shade50, borderRadius: BorderRadius.circular(6)),
                                  child: Text('รหัส: ${r['user_id'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.amber.shade300)),
                                  child: const Text('กำลังดำเนินการ', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 11)),
                                ),
                                const Spacer(),
                                Text('${r['days']} วัน', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1B5E20))),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('${r['full_name']} (${r['position']})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 3),
                            Text('ประเภท: ${r['category']}', style: const TextStyle(fontSize: 12.5, color: Colors.black87)),
                            Text('วันที่: ${r['start_date']} ถึง ${r['end_date']}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                            const Divider(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_note, color: Colors.blue, size: 20),
                                  tooltip: 'แก้ไขคำขอ',
                                  onPressed: () => _showEditRequestDialog(r),
                                ),
                                const SizedBox(width: 4),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF1B5E20),
                                    side: const BorderSide(color: Color(0xFF1B5E20)),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  ),
                                  icon: const Icon(Icons.picture_as_pdf, size: 15),
                                  label: const Text('ดู PDF', style: TextStyle(fontSize: 11.5)),
                                  onPressed: () => _openAdminPdfPreview(r),
                                ),
                                const SizedBox(width: 6),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1B5E20),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  ),
                                  icon: processingReqId == r['id']
                                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                      : const Icon(Icons.flash_on, size: 15),
                                  label: const Text('Force', style: TextStyle(fontSize: 11.5)),
                                  onPressed: processingReqId == r['id'] ? null : () => _forceApprove(r['id']),
                                ),
                                const SizedBox(width: 6),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red,
                                    side: BorderSide(color: Colors.red.shade200),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  ),
                                  icon: const Icon(Icons.delete_forever, size: 15),
                                  label: const Text('ลบ', style: TextStyle(fontSize: 11.5)),
                                  onPressed: () => _deleteRequestWithRollback(r),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                )
              else
                Card(
                  elevation: 1.5,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Table(
                      border: TableBorder.all(color: Colors.grey.shade200, width: 1),
                      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                      columnWidths: const {
                        0: FlexColumnWidth(0.95),
                        1: FlexColumnWidth(2.1),
                        2: FlexColumnWidth(1.7),
                        3: FlexColumnWidth(1.8),
                        4: FlexColumnWidth(1.15),
                        5: FlexColumnWidth(1.9),
                      },
                      children: [
                        TableRow(
                          decoration: const BoxDecoration(color: Color(0xFFF5F5F5)),
                          children: const [
                            Padding(padding: EdgeInsets.all(10), child: Text('รหัสพนักงาน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('ผู้ยื่นคำขอ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('ประเภทคำร้อง', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('ช่วงเวลา / จำนวนวัน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('สถานะ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('คำสั่งแอดมิน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13), textAlign: TextAlign.center)),
                          ],
                        ),
                        for (final r in pendingReqs)
                          TableRow(
                            children: [
                              Padding(padding: const EdgeInsets.all(10), child: Text('${r['user_id'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.w600))),
                              Padding(padding: const EdgeInsets.all(10), child: Text('${r['full_name']}\n(${r['position']})', style: const TextStyle(fontSize: 12.5))),
                              Padding(padding: const EdgeInsets.all(10), child: Text('${r['category']}', style: const TextStyle(fontWeight: FontWeight.w600))),
                              Padding(padding: const EdgeInsets.all(10), child: Text('${r['start_date']} ถึง ${r['end_date']}\n(${r['days']} วัน)', style: const TextStyle(fontSize: 12))),
                              Padding(
                                padding: const EdgeInsets.all(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.amber.shade300)),
                                  child: const Text('กำลังดำเนินการ', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 11.5)),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.all(4),
                                      constraints: const BoxConstraints(),
                                      icon: const Icon(Icons.edit_note, color: Colors.blue, size: 20),
                                      tooltip: 'แก้ไขรายละเอียดคำขอ',
                                      onPressed: () => _showEditRequestDialog(r),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.all(4),
                                      constraints: const BoxConstraints(),
                                      icon: const Icon(Icons.picture_as_pdf, color: Color(0xFF1B5E20), size: 20),
                                      tooltip: 'ดูรายละเอียดเอกสาร PDF',
                                      onPressed: () => _openAdminPdfPreview(r),
                                    ),
                                    const SizedBox(width: 4),
                                    processingReqId == r['id']
                                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.green))
                                        : IconButton(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.all(4),
                                            constraints: const BoxConstraints(),
                                            icon: const Icon(Icons.bolt, color: Colors.green, size: 22),
                                            tooltip: 'Force Approve (อนุมัติทันทีและย้ายไปประวัติ)',
                                            onPressed: () => _forceApprove(r['id']),
                                          ),
                                    const SizedBox(width: 4),
                                    processingReqId == r['id']
                                        ? const SizedBox()
                                        : IconButton(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.all(4),
                                            constraints: const BoxConstraints(),
                                            icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                            tooltip: 'ลบคำขอทิ้ง',
                                            onPressed: () => _deleteRequestWithRollback(r),
                                          ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRequestHistoryTab() {
    final historyReqs = allRequests.where((r) {
      if (r['status'] == 'กำลังดำเนินการ') return false;
      if (!_filterRequestByTime(r, selectedHistoryTimeFilter, customStart: customHistoryStartDate, customEnd: customHistoryEndDate)) return false;
      final q = historySearchQuery.trim().toLowerCase();
      if (q.isEmpty) return true;
      final uId = (r['user_id'] ?? '').toString().toLowerCase();
      final name = (r['full_name'] ?? '').toString().toLowerCase();
      return uId.contains(q) || name.contains(q);
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 750;

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                elevation: 1.5,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      isMobile
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('ประวัติคำขอทั้งระบบ (${historyReqs.length} รายการ)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 10),
                                TextField(
                                  decoration: InputDecoration(
                                    hintText: 'ค้นหาด้วยรหัสพนักงาน หรือชื่อ...',
                                    prefixIcon: const Icon(Icons.search, size: 20),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  onChanged: (val) => setState(() => historySearchQuery = val),
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Text('ประวัติคำขอทั้งระบบ (${historyReqs.length} รายการ)', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                                const Spacer(),
                                SizedBox(
                                  width: 280,
                                  child: TextField(
                                    decoration: InputDecoration(
                                      hintText: 'ค้นหาด้วยรหัสพนักงาน หรือชื่อ...',
                                      prefixIcon: const Icon(Icons.search, size: 20),
                                      isDense: true,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    onChanged: (val) => setState(() => historySearchQuery = val),
                                  ),
                                ),
                              ],
                            ),
                      const SizedBox(height: 12),
                      _buildTimeFilterBar(
                        currentValue: selectedHistoryTimeFilter,
                        onChanged: (val) => setState(() => selectedHistoryTimeFilter = val),
                        customStart: customHistoryStartDate,
                        customEnd: customHistoryEndDate,
                        onCustomDatePicked: (start, end) {
                          setState(() {
                            customHistoryStartDate = start;
                            customHistoryEndDate = end;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              if (historyReqs.isEmpty)
                Card(
                  elevation: 1.5,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: Text('ยังไม่มีประวัติคำขอในระบบ', style: TextStyle(color: Colors.grey, fontSize: 14))),
                  ),
                )
              else if (isMobile)
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: historyReqs.length,
                  itemBuilder: (context, idx) {
                    final r = historyReqs[idx];
                    final isApproved = r['status'].toString().contains('อนุมัติ');

                    return Card(
                      elevation: 1,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: Colors.blueGrey.shade50, borderRadius: BorderRadius.circular(6)),
                                  child: Text('รหัส: ${r['user_id'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isApproved ? Colors.green.shade50 : Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: isApproved ? Colors.green.shade300 : Colors.red.shade300),
                                  ),
                                  child: Text(
                                    '${r['status']}',
                                    style: TextStyle(color: isApproved ? Colors.green.shade900 : Colors.red.shade900, fontWeight: FontWeight.bold, fontSize: 11),
                                  ),
                                ),
                                const Spacer(),
                                Text('${r['days']} วัน', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('${r['full_name']} (${r['position']})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 3),
                            Text('ประเภท: ${r['category']}', style: const TextStyle(fontSize: 12.5, color: Colors.black87)),
                            Text('วันที่: ${r['start_date']} ถึง ${r['end_date']}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                            const Divider(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_note, color: Colors.blue, size: 20),
                                  tooltip: 'แก้ไขรายละเอียดคำขอ',
                                  onPressed: () => _showEditRequestDialog(r),
                                ),
                                const SizedBox(width: 4),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF1B5E20),
                                    side: const BorderSide(color: Color(0xFF1B5E20)),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  ),
                                  icon: const Icon(Icons.picture_as_pdf, size: 15),
                                  label: const Text('ดู PDF', style: TextStyle(fontSize: 11.5)),
                                  onPressed: () => _openAdminPdfPreview(r),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                  tooltip: 'ลบคำขอนี้',
                                  onPressed: () => _deleteRequestWithRollback(r),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                )
              else
                Card(
                  elevation: 1.5,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Table(
                      border: TableBorder.all(color: Colors.grey.shade200, width: 1),
                      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                      columnWidths: const {
                        0: FlexColumnWidth(0.95),
                        1: FlexColumnWidth(2.1),
                        2: FlexColumnWidth(1.7),
                        3: FlexColumnWidth(1.8),
                        4: FlexColumnWidth(1.3),
                        5: FlexColumnWidth(1.5),
                      },
                      children: [
                        TableRow(
                          decoration: const BoxDecoration(color: Color(0xFFF5F5F5)),
                          children: const [
                            Padding(padding: EdgeInsets.all(10), child: Text('รหัสพนักงาน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('ผู้ยื่นคำขอ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('ประเภทคำร้อง', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('ช่วงเวลา / จำนวนวัน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('สถานะการอนุมัติ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            Padding(padding: EdgeInsets.all(10), child: Text('คำสั่งแอดมิน', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13), textAlign: TextAlign.center)),
                          ],
                        ),
                        for (final r in historyReqs)
                          TableRow(
                            children: [
                              Padding(padding: const EdgeInsets.all(10), child: Text('${r['user_id'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.w600))),
                              Padding(padding: const EdgeInsets.all(10), child: Text('${r['full_name']}\n(${r['position']})', style: const TextStyle(fontSize: 12.5))),
                              Padding(padding: const EdgeInsets.all(10), child: Text('${r['category']}', style: const TextStyle(fontWeight: FontWeight.w600))),
                              Padding(padding: const EdgeInsets.all(10), child: Text('${r['start_date']} ถึง ${r['end_date']}\n(${r['days']} วัน)', style: const TextStyle(fontSize: 12))),
                              Padding(
                                padding: const EdgeInsets.all(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: r['status'].toString().contains('อนุมัติ') ? Colors.green.shade50 : Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: r['status'].toString().contains('อนุมัติ') ? Colors.green.shade300 : Colors.red.shade300),
                                  ),
                                  child: Text(
                                    '${r['status']}',
                                    style: TextStyle(
                                      color: r['status'].toString().contains('อนุมัติ') ? Colors.green.shade900 : Colors.red.shade900,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.all(4),
                                      constraints: const BoxConstraints(),
                                      icon: const Icon(Icons.edit_note, color: Colors.blue, size: 20),
                                      tooltip: 'แก้ไขรายละเอียดคำขอ',
                                      onPressed: () => _showEditRequestDialog(r),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.all(4),
                                      constraints: const BoxConstraints(),
                                      icon: const Icon(Icons.picture_as_pdf, color: Color(0xFF1B5E20), size: 20),
                                      tooltip: 'ดูรายละเอียดเอกสาร PDF',
                                      onPressed: () => _openAdminPdfPreview(r),
                                    ),
                                    const SizedBox(width: 4),
                                    processingReqId == r['id']
                                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.red))
                                        : IconButton(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.all(4),
                                            constraints: const BoxConstraints(),
                                            icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                            tooltip: 'ลบคำขอนี้ (คืนสถานะและโควตาวันลา)',
                                            onPressed: () => _deleteRequestWithRollback(r),
                                          ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatisticsTab() {
    final total = allUsers.length;

    final filteredRequestsByTime = allRequests.where((r) => _filterRequestByTime(r, selectedStatTimeFilter, customStart: customStatStartDate, customEnd: customStatEndDate)).toList();

    final pendingCount = filteredRequestsByTime.where((r) => r['status'] == 'กำลังดำเนินการ').length;
    final vacationCount = filteredRequestsByTime.where((r) => r['is_vacation'] == true || r['category'] == 'ลาพักผ่อน').length;
    final tripCount = filteredRequestsByTime.where((r) => r['is_trip'] == true || r['category'].toString().contains('ราชการ')).length;

    final Map<String, int> typeMap = {
      'ข้าราชการ': 0,
      'พนักงานประจำมหาวิทยาลัย': 0,
      'พนักงานอัตราจ้าง': 0,
    };
    for (final u in allUsers) {
      String t = (u['type'] ?? '').toString().trim();
      if (t.contains('มหาวิทยาลัย') || t.contains('มหาลัย')) t = 'พนักงานประจำมหาวิทยาลัย';
      if (t.contains('อัตราจ้าง')) t = 'พนักงานอัตราจ้าง';
      if (typeMap.containsKey(t)) {
        typeMap[t] = (typeMap[t] ?? 0) + 1;
      }
    }

    final Map<String, int> trackMap = {
      'อาจารย์ผู้สอน': 0,
      'อาจารย์สายสนับสนุน': 0,
    };
    for (final u in allUsers) {
      String a = (u['academic_track'] ?? u['academicTrack'] ?? '').toString().trim();
      if (a.contains('สนับสนุน')) {
        a = 'อาจารย์สายสนับสนุน';
      } else {
        a = 'อาจารย์ผู้สอน';
      }
      if (trackMap.containsKey(a)) {
        trackMap[a] = (trackMap[a] ?? 0) + 1;
      }
    }

    final Map<String, int> posMap = {};
    for (final p in kPositionOptions) {
      posMap[p] = 0;
    }
    for (final u in allUsers) {
      List<String> userPositions = [];
      if (u['positions'] is List && (u['positions'] as List).isNotEmpty) {
        userPositions = (u['positions'] as List).map((e) => e.toString().trim()).toList();
      } else {
        final rawPos = (u['position'] ?? '').toString();
        userPositions = rawPos.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      }

      for (var p in userPositions) {
        final cleanP = p.replaceAll(' ดร.', '').replaceAll('ดร.', '').trim();
        if (posMap.containsKey(cleanP)) {
          posMap[cleanP] = (posMap[cleanP] ?? 0) + 1;
        } else if (posMap.containsKey(p)) {
          posMap[p] = (posMap[p] ?? 0) + 1;
        }
      }
    }

    final Map<String, int> roleMap = {};
    for (final r in kSortedRoles) {
      roleMap[r] = 0;
    }
    for (final u in allUsers) {
      final r = (u['role'] ?? '').toString().trim();
      if (roleMap.containsKey(r)) {
        roleMap[r] = (roleMap[r] ?? 0) + 1;
      } else if (r == 'ประธานสาขา') {
        roleMap['ประธานสาขาวิชา'] = (roleMap['ประธานสาขาวิชา'] ?? 0) + 1;
      }
    }

    final Map<String, int> budgetMap = {
      'งบประมาณแผ่นดิน': 0,
      'งบประมาณรายได้': 0,
    };
    for (final u in allUsers) {
      final t = (u['type'] ?? '').toString().trim();
      if (t.contains('รายได้')) {
        budgetMap['งบประมาณรายได้'] = (budgetMap['งบประมาณรายได้'] ?? 0) + 1;
      } else {
        budgetMap['งบประมาณแผ่นดิน'] = (budgetMap['งบประมาณแผ่นดิน'] ?? 0) + 1;
      }
    }

    final Map<String, int> deptMap = {
      for (final d in kFacultyDepartments) d: 0,
    };
    for (final u in allUsers) {
      final d = (u['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์').toString().trim();
      if (deptMap.containsKey(d)) {
        deptMap[d] = (deptMap[d] ?? 0) + 1;
      } else if (d.isNotEmpty) {
        deptMap[d] = (deptMap[d] ?? 0) + 1;
      }
    }

    // -----------------------------------------------------------
    // นับจำนวนการยื่นคำร้องแยกตามประเภทที่มีจริงในระบบ (5 หมวดหมู่)
    // -----------------------------------------------------------
    int sickCount = 0;
    int personalCount = 0;
    int vacationReqCount = 0;
    int tripNoExpCount = 0;
    int tripWithExpCount = 0;

    bool isTripWithExpHelper(Map<String, dynamic> r) {
      final cat = (r['category'] ?? '').toString();
      return !cat.contains('ไม่เบิก') &&
          (cat.contains('เบิกค่าใช้จ่าย') ||
           r['is_expense_claim'] == true ||
           r['isExpenseClaim'] == true);
    }

    for (final req in filteredRequestsByTime) {
      final cat = (req['category'] ?? '').toString();
      final isVac = req['is_vacation'] == true || req['isVacation'] == true;
      final isTrip = req['is_trip'] == true || req['isTrip'] == true || cat.contains('ราชการ');

      if (cat == 'ลาป่วย') {
        sickCount++;
      } else if (cat == 'ลากิจส่วนตัว') {
        personalCount++;
      } else if (isVac || cat == 'ลาพักผ่อน') {
        vacationReqCount++;
      } else if (isTrip) {
        if (isTripWithExpHelper(req)) {
          tripWithExpCount++;
        } else {
          tripNoExpCount++;
        }
      }
    }

    final Map<String, int> requestTypeMap = {
      'ไปราชการ (ไม่เบิกค่าใช้จ่าย)': tripNoExpCount,
      'ไปราชการ (เบิกค่าใช้จ่าย)': tripWithExpCount,
      'ลาป่วย': sickCount,
      'ลากิจส่วนตัว': personalCount,
      'ลาพักผ่อน': vacationReqCount,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 750;

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('แดชบอร์ดสรุปสถิติบุคลากรระดับคณะ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      Text('คลิกที่เปอร์เซ็นต์หรือรายการสถิติเพื่อไปยังหน้าจัดการบุคลากรพร้อมกรองข้อมูลให้อัตโนมัติ', style: TextStyle(color: Colors.grey, fontSize: 12.5)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade300)),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _buildTimeFilterBar(
                    currentValue: selectedStatTimeFilter,
                    onChanged: (val) => setState(() => selectedStatTimeFilter = val),
                    customStart: customStatStartDate,
                    customEnd: customStatEndDate,
                    onCustomDatePicked: (start, end) {
                      setState(() {
                        customStatStartDate = start;
                        customStatEndDate = end;
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(height: 14),

              if (!isMobile)
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _navigateToPersonnelWithFilter(
                          typeFilter: 'ทั้งหมด',
                          trackFilter: 'ทั้งหมด',
                          positionFilter: 'ทั้งหมด',
                          roleFilter: 'ทั้งหมด',
                          budgetFilter: 'ทั้งหมด',
                          departmentFilter: 'ทั้งหมด',
                        ),
                        child: _buildSummaryStatCard('บุคลากรทั้งหมด (คลิกดูหน้าจัดการ)', '$total ท่าน', Icons.people, Colors.indigo),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () => _showDrillDownRequestListDialog(
                          title: 'รายการคำขอรอการพิจารณา',
                          groupName: 'กำลังดำเนินการ',
                          requests: filteredRequestsByTime.where((r) => r['status'] == 'กำลังดำเนินการ').toList(),
                        ),
                        child: _buildSummaryStatCard('รอการพิจารณา (กดดู)', '$pendingCount รายการ', Icons.pending_actions, Colors.amber.shade800),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () => _showDrillDownRequestListDialog(
                          title: 'รายการคำขอลาพักผ่อน',
                          groupName: 'ลาพักผ่อน',
                          requests: filteredRequestsByTime.where((r) => r['is_vacation'] == true || r['category'] == 'ลาพักผ่อน').toList(),
                        ),
                        child: _buildSummaryStatCard('คำขอลาพักผ่อน (กดดู)', '$vacationCount รายการ', Icons.beach_access, Colors.teal),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () => _showDrillDownRequestListDialog(
                          title: 'รายการคำขอไปราชการ',
                          groupName: 'ไปราชการทั้งหมด',
                          requests: filteredRequestsByTime.where((r) => r['is_trip'] == true || r['category'].toString().contains('ราชการ')).toList(),
                        ),
                        child: _buildSummaryStatCard('คำขอไปราชการ (กดดู)', '$tripCount รายการ', Icons.flight_takeoff, Colors.blue),
                      ),
                    ),
                  ],
                )
              else
                Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => _navigateToPersonnelWithFilter(
                              typeFilter: 'ทั้งหมด',
                              trackFilter: 'ทั้งหมด',
                              positionFilter: 'ทั้งหมด',
                              roleFilter: 'ทั้งหมด',
                              budgetFilter: 'ทั้งหมด',
                              departmentFilter: 'ทั้งหมด',
                            ),
                            child: _buildSummaryStatCard('บุคลากรทั้งหมด', '$total ท่าน', Icons.people, Colors.indigo),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: () => _showDrillDownRequestListDialog(
                              title: 'รายการคำขอรอการพิจารณา',
                              groupName: 'กำลังดำเนินการ',
                              requests: filteredRequestsByTime.where((r) => r['status'] == 'กำลังดำเนินการ').toList(),
                            ),
                            child: _buildSummaryStatCard('รอการพิจารณา', '$pendingCount รายการ', Icons.pending_actions, Colors.amber.shade800),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => _showDrillDownRequestListDialog(
                              title: 'รายการคำขอลาพักผ่อน',
                              groupName: 'ลาพักผ่อน',
                              requests: filteredRequestsByTime.where((r) => r['is_vacation'] == true || r['category'] == 'ลาพักผ่อน').toList(),
                            ),
                            child: _buildSummaryStatCard('คำขอลาพักผ่อน', '$vacationCount รายการ', Icons.beach_access, Colors.teal),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: () => _showDrillDownRequestListDialog(
                              title: 'รายการคำขอไปราชการ',
                              groupName: 'ไปราชการทั้งหมด',
                              requests: filteredRequestsByTime.where((r) => r['is_trip'] == true || r['category'].toString().contains('ราชการ')).toList(),
                            ),
                            child: _buildSummaryStatCard('คำขอไปราชการ', '$tripCount รายการ', Icons.flight_takeoff, Colors.blue),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              const SizedBox(height: 18),

              if (isMobile) ...[
                _buildPieChartCard(
                  title: '1. จำแนกตามประเภทบุคลากร (คลิกเพื่อกรองหน้าจัดการ)',
                  icon: Icons.badge_outlined,
                  dataMap: typeMap,
                  total: total,
                  palette: const [Color(0xFF3F51B5), Color(0xFF009688), Color(0xFFFF9800), Color(0xFFE91E63)],
                  onItemTap: (key) => _navigateToPersonnelWithFilter(typeFilter: key),
                ),
                const SizedBox(height: 14),
                _buildPieChartCard(
                  title: '2. จำแนกตามสายงานวิชาการ (คลิกเพื่อกรองหน้าจัดการ)',
                  icon: Icons.school_outlined,
                  dataMap: trackMap,
                  total: total,
                  palette: const [Color(0xFF00897B), Color(0xFF5C6BC0)],
                  onItemTap: (key) => _navigateToPersonnelWithFilter(trackFilter: key),
                ),
                const SizedBox(height: 14),
                _buildPieChartCard(
                  title: '3. จำแนกตามแหล่งงบประมาณ (แผ่นดิน / รายได้) (คลิกเพื่อกรอง)',
                  icon: Icons.account_balance_wallet_outlined,
                  dataMap: budgetMap,
                  total: total,
                  palette: const [Color(0xFF1D4ED8), Color(0xFFD97706)],
                  onItemTap: (key) => _navigateToPersonnelWithFilter(budgetFilter: key),
                ),
                const SizedBox(height: 14),
                _buildPieChartCard(
                  title: '4. จำแนกตามสิทธิ์ในระบบ (Role) (คลิกเพื่อกรองหน้าจัดการ)',
                  icon: Icons.admin_panel_settings_outlined,
                  dataMap: roleMap,
                  total: total,
                  palette: const [
                    Color(0xFFE53935), Color(0xFF00ACC1), Color(0xFF43A047), Color(0xFFFB8C00),
                    Color(0xFF1E88E5), Color(0xFF8E24AA), Color(0xFF5E35B1)
                  ],
                  onItemTap: (key) => _navigateToPersonnelWithFilter(roleFilter: key),
                ),
                const SizedBox(height: 14),
                _buildPieChartCard(
                  title: '5. จำแนกตามตำแหน่งงาน (คลิกเพื่อกรองหน้าจัดการ)',
                  icon: Icons.work_outline,
                  dataMap: posMap,
                  total: total,
                  palette: const [
                    Color(0xFF00897B), Color(0xFF3949AB), Color(0xFF1E88E5), Color(0xFF0288D1),
                    Color(0xFF00ACC1), Color(0xFF43A047), Color(0xFF7CB342), Color(0xFFFB8C00),
                    Color(0xFF8E24AA), Color(0xFF6D4C41), Color(0xFF546E7A)
                  ],
                  onItemTap: (key) => _navigateToPersonnelWithFilter(positionFilter: key),
                ),
                const SizedBox(height: 14),
                _buildPieChartCard(
                  title: '6. จำแนกตามสาขาวิชา / หน่วยงาน (คลิกเพื่อกรองหน้าจัดการ)',
                  icon: Icons.domain_outlined,
                  dataMap: deptMap,
                  total: total,
                  palette: const [
                    Color(0xFF1B5E20), Color(0xFF1D4ED8), Color(0xFF0D9488), Color(0xFFD97706),
                    Color(0xFF7C3AED), Color(0xFFDB2777), Color(0xFF0284C7), Color(0xFFEA580C),
                    Color(0xFF4F46E5), Color(0xFF475569)
                  ],
                  onItemTap: (key) => _navigateToPersonnelWithFilter(departmentFilter: key),
                ),
              ] else ...[
                // แถวที่ 1: 3 การ์ดที่มีจำนวนรายการน้อย เรียงคู่กันเต็มแถวอย่างสมดุล
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildPieChartCard(
                        title: '1. จำแนกตามประเภทบุคลากร (คลิกเพื่อกรอง)',
                        icon: Icons.badge_outlined,
                        dataMap: typeMap,
                        total: total,
                        palette: const [Color(0xFF3F51B5), Color(0xFF009688), Color(0xFFFF9800), Color(0xFFE91E63)],
                        onItemTap: (key) => _navigateToPersonnelWithFilter(typeFilter: key),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildPieChartCard(
                        title: '2. จำแนกตามสายงานวิชาการ (คลิกเพื่อกรอง)',
                        icon: Icons.school_outlined,
                        dataMap: trackMap,
                        total: total,
                        palette: const [Color(0xFF00897B), Color(0xFF5C6BC0)],
                        onItemTap: (key) => _navigateToPersonnelWithFilter(trackFilter: key),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildPieChartCard(
                        title: '3. จำแนกตามแหล่งงบประมาณ (แผ่นดิน / รายได้)',
                        icon: Icons.account_balance_wallet_outlined,
                        dataMap: budgetMap,
                        total: total,
                        palette: const [Color(0xFF1D4ED8), Color(0xFFD97706)],
                        onItemTap: (key) => _navigateToPersonnelWithFilter(budgetFilter: key),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // แถวที่ 2: ตำแหน่งงาน (13 หมวด) คู่กับ สาขาวิชา / หน่วยงาน (10 หมวด)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildPieChartCard(
                        title: '4. จำแนกตามตำแหน่งงาน (คลิกเพื่อกรองหน้าจัดการ)',
                        icon: Icons.work_outline,
                        dataMap: posMap,
                        total: total,
                        palette: const [
                          Color(0xFF00897B), Color(0xFF3949AB), Color(0xFF1E88E5), Color(0xFF0288D1),
                          Color(0xFF00ACC1), Color(0xFF43A047), Color(0xFF7CB342), Color(0xFFFB8C00),
                          Color(0xFF8E24AA), Color(0xFF6D4C41), Color(0xFF546E7A)
                        ],
                        onItemTap: (key) => _navigateToPersonnelWithFilter(positionFilter: key),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildPieChartCard(
                        title: '5. จำแนกตามสาขาวิชา / หน่วยงาน (คลิกเพื่อกรองหน้าจัดการ)',
                        icon: Icons.domain_outlined,
                        dataMap: deptMap,
                        total: total,
                        palette: const [
                          Color(0xFF1B5E20), Color(0xFF1D4ED8), Color(0xFF0D9488), Color(0xFFD97706),
                          Color(0xFF7C3AED), Color(0xFFDB2777), Color(0xFF0284C7), Color(0xFFEA580C),
                          Color(0xFF4F46E5), Color(0xFF475569)
                        ],
                        onItemTap: (key) => _navigateToPersonnelWithFilter(departmentFilter: key),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // แถวที่ 3: สิทธิ์ในระบบ Role (7 หมวด) คู่กับ สัดส่วนคำร้องตามประเภทในระบบ (5 หมวด)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildPieChartCard(
                        title: '6. จำแนกตามสิทธิ์ในระบบ (Role) (คลิกเพื่อกรองหน้าจัดการ)',
                        icon: Icons.admin_panel_settings_outlined,
                        dataMap: roleMap,
                        total: total,
                        palette: const [
                          Color(0xFFE53935), Color(0xFF00ACC1), Color(0xFF43A047), Color(0xFFFB8C00),
                          Color(0xFF1E88E5), Color(0xFF8E24AA), Color(0xFF5E35B1)
                        ],
                        onItemTap: (key) => _navigateToPersonnelWithFilter(roleFilter: key),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildPieChartCard(
                        title: '7. สัดส่วนคำร้องตามประเภทในระบบ (คลิกดูรายการ)',
                        icon: Icons.pie_chart_outline_rounded,
                        dataMap: requestTypeMap,
                        total: filteredRequestsByTime.length,
                        unit: 'คำร้อง',
                        palette: const [
                          Color(0xFF1D4ED8),
                          Color(0xFF15803D),
                          Color(0xFFEA580C),
                          Color(0xFF0284C7),
                          Color(0xFF0D9488),
                        ],
                        onItemTap: (key) {
                          List<Map<String, dynamic>> matched = [];
                          if (key == 'ไปราชการ (ไม่เบิกค่าใช้จ่าย)') {
                            matched = filteredRequestsByTime.where((r) => (r['is_trip'] == true || r['category'].toString().contains('ราชการ')) && !isTripWithExpHelper(r)).toList();
                          } else if (key == 'ไปราชการ (เบิกค่าใช้จ่าย)') {
                            matched = filteredRequestsByTime.where((r) => (r['is_trip'] == true || r['category'].toString().contains('ราชการ')) && isTripWithExpHelper(r)).toList();
                          } else if (key == 'ลาป่วย') {
                            matched = filteredRequestsByTime.where((r) => r['category'] == 'ลาป่วย').toList();
                          } else if (key == 'ลากิจส่วนตัว') {
                            matched = filteredRequestsByTime.where((r) => r['category'] == 'ลากิจส่วนตัว').toList();
                          } else if (key == 'ลาพักผ่อน') {
                            matched = filteredRequestsByTime.where((r) => r['is_vacation'] == true || r['category'] == 'ลาพักผ่อน').toList();
                          }
                          _showDrillDownRequestListDialog(title: 'สถิติคำร้อง: $key', groupName: key, requests: matched);
                        },
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),

              Card(
                elevation: 1.5,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.assignment_turned_in_outlined, color: Color(0xFF1B5E20)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'สรุปจำนวนคำร้องแยกตามแบบฟอร์มในระบบ (${selectedStatTimeFilter.startsWith('กำหนด') && customStatStartDate != null && customStatEndDate != null ? '${formatThaiDate(customStatStartDate)} - ${formatThaiDate(customStatEndDate)}' : selectedStatTimeFilter})',
                              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      LayoutBuilder(
                        builder: (context, boxCons) {
                          final cards = [
                            _buildSimpleStat('ไปราชการ (ไม่เบิกงบ)', '$tripNoExpCount รายการ', const Color(0xFF1D4ED8), onTap: () {
                              final matched = filteredRequestsByTime.where((r) => (r['is_trip'] == true || r['category'].toString().contains('ราชการ')) && !isTripWithExpHelper(r)).toList();
                              _showDrillDownRequestListDialog(title: 'รายการไปราชการ (ไม่เบิกค่าใช้จ่าย)', groupName: 'ไปราชการ (ไม่เบิกค่าใช้จ่าย)', requests: matched);
                            }),
                            _buildSimpleStat('ไปราชการ (เบิกงบ)', '$tripWithExpCount รายการ', const Color(0xFF15803D), onTap: () {
                              final matched = filteredRequestsByTime.where((r) => (r['is_trip'] == true || r['category'].toString().contains('ราชการ')) && isTripWithExpHelper(r)).toList();
                              _showDrillDownRequestListDialog(title: 'รายการไปราชการ (เบิกค่าใช้จ่าย)', groupName: 'ไปราชการ (เบิกค่าใช้จ่าย)', requests: matched);
                            }),
                            _buildSimpleStat('ลาป่วย', '$sickCount รายการ', Colors.orange.shade800, onTap: () {
                              final matched = filteredRequestsByTime.where((r) => r['category'] == 'ลาป่วย').toList();
                              _showDrillDownRequestListDialog(title: 'รายการคำร้องลาป่วย', groupName: 'ลาป่วย', requests: matched);
                            }),
                            _buildSimpleStat('ลากิจส่วนตัว', '$personalCount รายการ', Colors.blue.shade800, onTap: () {
                              final matched = filteredRequestsByTime.where((r) => r['category'] == 'ลากิจส่วนตัว').toList();
                              _showDrillDownRequestListDialog(title: 'รายการคำร้องลากิจส่วนตัว', groupName: 'ลากิจส่วนตัว', requests: matched);
                            }),
                            _buildSimpleStat('ลาพักผ่อน', '$vacationReqCount รายการ', Colors.teal.shade800, onTap: () {
                              final matched = filteredRequestsByTime.where((r) => r['is_vacation'] == true || r['category'] == 'ลาพักผ่อน').toList();
                              _showDrillDownRequestListDialog(title: 'รายการคำร้องลาพักผ่อน', groupName: 'ลาพักผ่อน', requests: matched);
                            }),
                          ];

                          if (boxCons.maxWidth >= 720) {
                            return Row(
                              children: [
                                for (int i = 0; i < cards.length; i++) ...[
                                  Expanded(child: cards[i]),
                                  if (i < cards.length - 1) const SizedBox(width: 10),
                                ],
                              ],
                            );
                          }
                          return Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: cards.map((c) => SizedBox(width: (boxCons.maxWidth - 10) / 2, child: c)).toList(),
                          );
                        },
                      ),
                      if (isMobile) ...[
                        const SizedBox(height: 16),
                        PersonnelPieChart(
                          dataMap: requestTypeMap,
                          totalCount: filteredRequestsByTime.length,
                          unit: 'รายการ',
                          palette: const [
                            Color(0xFF1D4ED8),
                            Color(0xFF15803D),
                            Color(0xFFEA580C),
                            Color(0xFF0284C7),
                            Color(0xFF0D9488),
                          ],
                          onItemTap: (key) {
                            List<Map<String, dynamic>> matched = [];
                            if (key == 'ไปราชการ (ไม่เบิกค่าใช้จ่าย)') {
                              matched = filteredRequestsByTime.where((r) => (r['is_trip'] == true || r['category'].toString().contains('ราชการ')) && !isTripWithExpHelper(r)).toList();
                            } else if (key == 'ไปราชการ (เบิกค่าใช้จ่าย)') {
                              matched = filteredRequestsByTime.where((r) => (r['is_trip'] == true || r['category'].toString().contains('ราชการ')) && isTripWithExpHelper(r)).toList();
                            } else if (key == 'ลาป่วย') {
                              matched = filteredRequestsByTime.where((r) => r['category'] == 'ลาป่วย').toList();
                            } else if (key == 'ลากิจส่วนตัว') {
                              matched = filteredRequestsByTime.where((r) => r['category'] == 'ลากิจส่วนตัว').toList();
                            } else if (key == 'ลาพักผ่อน') {
                              matched = filteredRequestsByTime.where((r) => r['is_vacation'] == true || r['category'] == 'ลาพักผ่อน').toList();
                            }
                            _showDrillDownRequestListDialog(title: 'สถิติคำร้อง: $key', groupName: key, requests: matched);
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPieChartCard({
    required String title,
    required IconData icon,
    required Map<String, int> dataMap,
    required int total,
    required List<Color> palette,
    String unit = 'ท่าน',
    void Function(String key)? onItemTap,
  }) {
    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: palette.first, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title, 
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: palette.first),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            PersonnelPieChart(
              dataMap: dataMap,
              totalCount: total,
              unit: unit,
              palette: palette,
              onItemTap: onItemTap,
            ),
          ],
        ),
      ),
    );
  }
}

// ====================================================
// วิดเจ็ตกราฟวงกลม Donut Pie Chart (แสดงผลทุกหมวดหมู่รวม 0%)
// ====================================================
class PersonnelPieChart extends StatelessWidget {
  final Map<String, int> dataMap;
  final int totalCount;
  final String unit;
  final List<Color> palette;
  final void Function(String key)? onItemTap;

  const PersonnelPieChart({
    super.key,
    required this.dataMap,
    required this.totalCount,
    this.unit = 'ท่าน',
    required this.palette,
    this.onItemTap,
  });

  @override
  Widget build(BuildContext context) {
    if (dataMap.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: Text('ไม่มีข้อมูลสถิติ', style: TextStyle(color: Colors.grey, fontSize: 13))),
      );
    }

    final entries = dataMap.entries.toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isVeryNarrow = constraints.maxWidth < 280;
        final chartWidget = SizedBox(
          width: 95,
          height: 95,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(88, 88),
                painter: _PieChartPainter(
                  entries: entries,
                  total: totalCount,
                  colors: palette,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$totalCount',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.black87),
                  ),
                  Text(
                    unit,
                    style: const TextStyle(fontSize: 9.5, color: Colors.grey),
                  ),
                ],
              ),
            ],
          ),
        );

        final legendWidget = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(entries.length, (index) {
            final e = entries[index];
            final color = palette[index % palette.length];
            final pct = totalCount > 0 ? (e.value / totalCount * 100).toStringAsFixed(1) : '0.0';

            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onItemTap != null ? () => onItemTap!(e.key) : null,
                hoverColor: color.withValues(alpha: 0.08),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          e.key,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: const Color(0xFF0F172A),
                            fontWeight: onItemTap != null ? FontWeight.w600 : FontWeight.normal,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${e.value} $unit ',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '$pct%',
                          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 10),
                        ),
                      ),
                      if (onItemTap != null) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.chevron_right, size: 14, color: Colors.grey.shade400),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        );

        if (isVeryNarrow) {
          return Column(
            children: [
              chartWidget,
              const SizedBox(height: 12),
              legendWidget,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            chartWidget,
            const SizedBox(width: 14),
            Expanded(child: legendWidget),
          ],
        );
      },
    );
  }
}

class _PieChartPainter extends CustomPainter {
  final List<MapEntry<String, int>> entries;
  final int total;
  final List<Color> colors;

  _PieChartPainter({
    required this.entries,
    required this.total,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    const strokeWidth = 14.0;
    const double twoPi = 6.283185307179586;

    if (total == 0) {
      final paint = Paint()
        ..color = Colors.grey.shade300
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawArc(rect, 0, twoPi, false, paint);
      return;
    }

    double startAngle = -1.5707963267948966;

    for (int i = 0; i < entries.length; i++) {
      if (entries[i].value <= 0) continue;
      final sweepAngle = (entries[i].value / total) * twoPi;
      final paint = Paint()
        ..color = colors[i % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;

      canvas.drawArc(rect, startAngle, sweepAngle, false, paint);
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
