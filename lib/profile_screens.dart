import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';


import 'global_state.dart';
import 'admin_console.dart' hide thaiMonths, formatThaiDate, parseThaiDate;
import 'leave_screens.dart';

// ====================================================
// ค่าคงที่สำหรับคำนำหน้า ตำแหน่ง สังกัด และสาขาวิชา
// ====================================================
const List<String> kThaiTitles = [
  'อาจารย์',
  'ดร.',
  'ผู้ช่วยศาสตราจารย์',
  'ผู้ช่วยศาสตราจารย์ ดร.',
  'รองศาสตราจารย์',
  'รองศาสตราจารย์ ดร.',
  'ศาสตราจารย์',
  'ศาสตราจารย์ ดร.',
  'นาย',
  'นาง',
  'นางสาว',
  'ว่าที่ร้อยตรี',
  'ว่าที่ร้อยตรีหญิง',
  'ว่าที่ร้อยโท',
  'ว่าที่ร้อยโทหญิง',
  'ว่าที่ร้อยเอก',
  'ว่าที่ร้อยเอกหญิง',
  'ร้อยตรี',
  'ร้อยโท',
  'ร้อยเอก',
  'พันตรี',
  'พันโท',
  'พันเอก',
];

const Map<String, String> kTitleMapping = {
  'อาจารย์': 'Lect.',
  'ดร.': 'Dr.',
  'ผู้ช่วยศาสตราจารย์': 'Asst. Prof.',
  'ผู้ช่วยศาสตราจารย์ ดร.': 'Asst. Prof. Dr.',
  'รองศาสตราจารย์': 'Assoc. Prof.',
  'รองศาสตราจารย์ ดร.': 'Assoc. Prof. Dr.',
  'ศาสตราจารย์': 'Prof.',
  'ศาสตราจารย์ ดร.': 'Prof. Dr.',
  'นาย': 'Mr.',
  'นาง': 'Mrs.',
  'นางสาว': 'Miss',
  'ว่าที่ร้อยตรี': 'Acting Sub Lt.',
  'ว่าที่ร้อยตรีหญิง': 'Acting Sub Lt.',
  'ว่าที่ร้อยโท': 'Acting Lt.',
  'ว่าที่ร้อยโทหญิง': 'Acting Lt.',
  'ว่าที่ร้อยเอก': 'Acting Capt.',
  'ว่าที่ร้อยเอกหญิง': 'Acting Capt.',
  'ร้อยตรี': 'Sub Lt.',
  'ร้อยโท': 'Lt.',
  'ร้อยเอก': 'Capt.',
  'พันตรี': 'Maj.',
  'พันโท': 'Lt. Col.',
  'พันเอก': 'Col.',
};

const List<String> kAcademicPositions = [
  'อาจารย์',
  'ผู้ช่วยศาสตราจารย์',
  'รองศาสตราจารย์',
  'ศาสตราจารย์',
];

const List<String> kAdminPositions = [
  'คณบดี',
  'รองคณบดี',
  'ผู้ช่วยคณบดี',
  'ประธานสาขาวิชา',
  'หัวหน้าสำนักงานคณบดี',
  'เจ้าหน้าที่บริหารงานทั่วไป',
  'นักวิชาการศึกษา',
  'นักวิชาการคอมพิวเตอร์',
  'นักวิเคราะห์นโยบายและแผน',
];

const List<String> kPositionOptions = [
  ...kAcademicPositions,
  ...kAdminPositions,
];

const List<String> kTypeOptions = [
  'ข้าราชการ',
  'พนักงานประจำมหาวิทยาลัย',
  'พนักงานอัตราจ้าง',
];

const List<String> kContractBudgetSources = [
  'งบประมาณแผ่นดิน',
  'งบประมาณรายได้',
];

const List<String> kAcademicTrackOptions = [
  'สอน',
  'สนับสนุน',
];

const List<String> kFacultyDepartments = [
  'สาขาวิชาวิทยาการคอมพิวเตอร์',
  'สาขาวิชาสาธารณสุขศาสตร์',
  'สาขาวิชาศิลปะและนวัตกรรมการออกแบบ',
  'สาขาวิชานวัตกรรมอาหารสร้างสรรค์และโภชนาการ',
  'สาขาวิชาบริหารธุรกิจ (ธุรกิจดิจิทัล)',
  'สาขาวิชาบริหารธุรกิจ (ธุรกิจการค้าสมัยใหม่)',
  'สาขาวิชานิติศาสตร์',
  'สาขาวิชารัฐประศาสนศาสตร์',
  'สาขาวิชาการจัดการสุขภาพผู้สูงอายุ',
  'สำนักงานคณบดี (สายสนับสนุน)',
];

const List<String> availableSystemRoles = [
  'admin',
  'คณบดี',
  'รองคณบดี',
  'ผู้ช่วยคณบดี',
  'ประธานสาขาวิชา',
  'เจ้าหน้าที่',
  'อาจารย์',
];

int getRolePriority(String role) {
  switch (role.trim()) {
    case 'admin':
      return 99;
    case 'คณบดี':
      return 5;
    case 'รองคณบดี':
      return 4;
    case 'ผู้ช่วยคณบดี':
      return 3;
    case 'ประธานสาขาวิชา':
    case 'ประธานสาขา':
      return 2;
    case 'เจ้าหน้าที่':
      return 1;
    case 'อาจารย์':
    default:
      return 0;
  }
}

List<String> sortRolesByPriority(List<String> roles) {
  final copy = List<String>.from(roles);
  copy.sort((a, b) => getRolePriority(b).compareTo(getRolePriority(a)));
  return copy;
}

String determineHighestRole(List<String> roles) {
  if (roles.isEmpty) return 'อาจารย์';
  return sortRolesByPriority(roles).first;
}

List<String> deriveRolesFromPositions(List<String> positions) {
  final Set<String> roles = {};
  for (final p in positions) {
    if (p == 'คณบดี') {
      roles.add('คณบดี');
    } else if (p == 'รองคณบดี') {
      roles.add('รองคณบดี');
    } else if (p == 'ผู้ช่วยคณบดี') {
      roles.add('ผู้ช่วยคณบดี');
    } else if (p == 'ประธานสาขาวิชา') {
      roles.add('ประธานสาขาวิชา');
    } else if (kAdminPositions.contains(p)) {
      roles.add('เจ้าหน้าที่');
    } else if (kAcademicPositions.contains(p)) {
      roles.add('อาจารย์');
    }
  }
  if (roles.isEmpty) {
    roles.add('อาจารย์');
  }
  return sortRolesByPriority(roles.toList());
}

void openSelectPositionsDialog({
  required BuildContext context,
  required List<String> currentSelected,
  required void Function(List<String>) onSaved,
}) {
  final tempSelected = List<String>.from(currentSelected);
  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (dialogCtx, setDialogState) {
        Widget buildCheckboxGroup(String groupTitle, List<String> items, IconData icon) {
          const groupColor = Color(0xFF1B5E20);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: groupColor),
                    const SizedBox(width: 6),
                    Text(groupTitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: groupColor)),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF1B5E20).withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF1B5E20).withValues(alpha: 0.15)),
                ),
                child: Column(
                  children: items.map((pos) {
                    final isChecked = tempSelected.contains(pos);
                    return CheckboxListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      title: Text(
                        pos, 
                        style: TextStyle(
                          fontSize: 13, 
                          fontWeight: isChecked ? FontWeight.bold : FontWeight.normal,
                          color: isChecked ? const Color(0xFF1B5E20) : const Color(0xFF0F172A),
                        ),
                      ),
                      value: isChecked,
                      activeColor: const Color(0xFF1B5E20),
                      checkColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      onChanged: (val) {
                        setDialogState(() {
                          if (val == true) {
                            if (!tempSelected.contains(pos)) tempSelected.add(pos);
                          } else {
                            if (tempSelected.length > 1) {
                              tempSelected.remove(pos);
                            }
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
            ],
          );
        }

        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B5E20).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.badge_rounded, color: Color(0xFF1B5E20), size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('เลือกตำแหน่งที่ดำรงตำแหน่ง', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
              ),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('สามารถทำเครื่องหมายถูกเพื่อเลือกได้มากกว่า 1 ตำแหน่งตามจริง:', style: TextStyle(fontSize: 12, color: Colors.blueGrey)),
                  const SizedBox(height: 12),
                  buildCheckboxGroup('ตำแหน่งสายวิชาการ', kAcademicPositions, Icons.school_rounded),
                  buildCheckboxGroup('ตำแหน่งสายบริหารและสนับสนุน', kAdminPositions, Icons.account_balance_rounded),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1B5E20), 
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () {
                if (tempSelected.isNotEmpty) {
                  onSaved(tempSelected);
                  Navigator.pop(ctx);
                }
              },
              child: const Text('บันทึกตำแหน่ง', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    ),
  );
}

Widget buildPositionSelectorField({
  required BuildContext context,
  required List<String> selectedPositions,
  required void Function(List<String>) onPositionsChanged,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      InputDecorator(
        decoration: InputDecoration(
          labelText: 'ตำแหน่ง (สามารถเลือกได้มากกว่า 1 ตำแหน่ง) *',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          filled: true,
          fillColor: Colors.white,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (selectedPositions.isEmpty)
              InkWell(
                onTap: () => openSelectPositionsDialog(
                  context: context,
                  currentSelected: selectedPositions,
                  onSaved: onPositionsChanged,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('กดเพื่อเลือกตำแหน่ง...', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                      const Icon(Icons.arrow_drop_down, color: Color(0xFF1B5E20)),
                    ],
                  ),
                ),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final pos in selectedPositions)
                    Chip(
                      label: Text(pos, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20))),
                      backgroundColor: const Color(0xFFE8F5E9),
                      side: const BorderSide(color: Color(0xFFA5D6A7)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      deleteIcon: const Icon(Icons.close_rounded, size: 14, color: Color(0xFF1B5E20)),
                      onDeleted: selectedPositions.length > 1
                          ? () {
                              final updated = List<String>.from(selectedPositions)..remove(pos);
                              onPositionsChanged(updated);
                            }
                          : null,
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 16, color: Colors.white),
                    label: const Text('เลือกเพิ่ม/แก้ไข', style: TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.bold)),
                    backgroundColor: const Color(0xFF1B5E20),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 0,
                    side: BorderSide.none,
                    onPressed: () => openSelectPositionsDialog(
                      context: context,
                      currentSelected: selectedPositions,
                      onSaved: onPositionsChanged,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    ],
  );
}

class _DonutPainter extends CustomPainter {
  final List<double> percentages;
  final List<Color> colors;

  _DonutPainter({required this.percentages, required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;
    const strokeWidth = 16.0;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    if (percentages.isEmpty || percentages.every((p) => p == 0)) {
      paint.color = Colors.grey.shade200;
      canvas.drawCircle(center, radius, paint);
      return;
    }

    double startAngle = -math.pi / 2;
    for (int i = 0; i < percentages.length; i++) {
      final sweepAngle = percentages[i] * 2 * math.pi;
      if (sweepAngle > 0) {
        paint.color = colors[i % colors.length];
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          startAngle,
          sweepAngle,
          false,
          paint,
        );
        startAngle += sweepAngle;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) => true;
}

class SquareBoxIdInput extends StatefulWidget {
  final TextEditingController controller;
  final bool isThai;
  final bool readOnly;
  final String? Function(String?)? validator;

  const SquareBoxIdInput({
    super.key,
    required this.controller,
    required this.isThai,
    this.readOnly = false,
    this.validator,
  });

  @override
  State<SquareBoxIdInput> createState() => _SquareBoxIdInputState();
}

class _SquareBoxIdInputState extends State<SquareBoxIdInput> {
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleUpdate);
    _focusNode.addListener(_handleUpdate);
  }

  @override
  void didUpdateWidget(covariant SquareBoxIdInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleUpdate);
      widget.controller.addListener(_handleUpdate);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleUpdate);
    _focusNode.removeListener(_handleUpdate);
    _focusNode.dispose();
    super.dispose();
  }

  void _handleUpdate() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    final maxLength = widget.isThai ? 13 : 9;

    return FormField<String>(
      validator: widget.validator,
      initialValue: text,
      builder: (formState) {
        return Stack(
          alignment: Alignment.centerLeft,
          children: [
            InputDecorator(
              decoration: InputDecoration(
                labelText: widget.isThai
                    ? 'เลขบัตรประจำตัวประชาชน (13 หลัก) *'
                    : 'เลขหนังสือเดินทาง (Passport) *',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                errorText: formState.errorText,
                filled: widget.readOnly,
                fillColor: widget.readOnly ? const Color(0xFFF1F5F9) : null,
              ),
              isFocused: _focusNode.hasFocus,
              child: SizedBox(
                height: 32,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: widget.isThai ? _buildThaiIdBoxes(text) : _buildPassportBoxes(text),
                ),
              ),
            ),
            if (!widget.readOnly)
              Positioned.fill(
                child: TextField(
                  focusNode: _focusNode,
                  controller: widget.controller,
                  maxLength: maxLength,
                  keyboardType: widget.isThai ? TextInputType.number : TextInputType.text,
                  inputFormatters: widget.isThai
                      ? [FilteringTextInputFormatter.digitsOnly]
                      : [FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]'))],
                  cursorColor: Colors.transparent,
                  style: const TextStyle(color: Colors.transparent, fontSize: 1),
                  decoration: const InputDecoration(
                    counterText: '',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: (val) {
                    formState.didChange(val);
                    setState(() {});
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildBox(String char, bool isCurrent) {
    final hasChar = char.isNotEmpty;
    final isFocused = _focusNode.hasFocus && isCurrent && !widget.readOnly;

    return Container(
      width: 22,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isFocused
            ? const Color(0xFFE8F5E9)
            : (hasChar ? Colors.white : const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: isFocused
              ? const Color(0xFF1B5E20)
              : (hasChar ? const Color(0xFF2E7D32).withValues(alpha: 0.6) : Colors.grey.shade300),
          width: isFocused ? 1.5 : 1.0,
        ),
      ),
      child: Text(
        char,
        style: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.bold,
          color: Color(0xFF0F172A),
        ),
      ),
    );
  }

  Widget _buildDash() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Text(
        '-',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.grey.shade400),
      ),
    );
  }

  Widget _buildThaiIdBoxes(String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildBox(text.isNotEmpty ? text[0] : '', text.isEmpty),
        _buildDash(),
        for (int i = 1; i <= 4; i++) ...[
          _buildBox(text.length > i ? text[i] : '', text.length == i),
          if (i < 4) const SizedBox(width: 3),
        ],
        _buildDash(),
        for (int i = 5; i <= 9; i++) ...[
          _buildBox(text.length > i ? text[i] : '', text.length == i),
          if (i < 9) const SizedBox(width: 3),
        ],
        _buildDash(),
        for (int i = 10; i <= 11; i++) ...[
          _buildBox(text.length > i ? text[i] : '', text.length == i),
          if (i < 11) const SizedBox(width: 3),
        ],
        _buildDash(),
        _buildBox(text.length > 12 ? text[12] : '', text.length == 12),
      ],
    );
  }

  Widget _buildPassportBoxes(String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < 9; i++) ...[
          _buildBox(text.length > i ? text[i] : '', text.length == i),
          if (i < 8) const SizedBox(width: 4),
        ],
      ],
    );
  }
}

class MockLoginPage extends StatefulWidget {
  const MockLoginPage({super.key});

  @override
  State<MockLoginPage> createState() => _MockLoginPageState();
}

class _MockLoginPageState extends State<MockLoginPage> {
  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    _listenAuthEvents();
  }

  void _listenAuthEvents() {
    supabase.auth.onAuthStateChange.listen((data) async {
      final AuthChangeEvent event = data.event;
      final Session? session = data.session;

      if (event == AuthChangeEvent.signedIn && session != null) {
        final email = session.user.email ?? '';

        if (!email.toLowerCase().endsWith('@cpru.ac.th')) {
          await supabase.auth.signOut();
          if (mounted) {
            showAppSnackBar(
              context,
              message: 'เข้าสู่ระบบไม่สำเร็จ: กรุณาใช้อีเมลมหาวิทยาลัย (@cpru.ac.th) เท่านั้น',
              isError: true,
            );
          }
          return;
        }

        setState(() => isLoading = true);
        await SupabaseDataService.fetchUserProfile(email);
        if (appUserData['isActive'] == false || appUserData['is_active'] == false) {
          await supabase.auth.signOut();
          if (mounted) {
            setState(() => isLoading = false);
            showAppSnackBar(
              context,
              message: 'บัญชีนี้ถูกระงับการใช้งานแล้ว กรุณาติดต่อผู้ดูแลระบบ',
              isError: true,
            );
          }
          return;
        }
        await SupabaseDataService.fetchAllLeaveRequests();
        if (!mounted) return;
        setState(() => isLoading = false);

        _navigateBasedOnRole();
      }
    });
  }

  Future<void> _signInWithGoogle() async {
    setState(() => isLoading = true);
    try {
      await supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: Uri.base.origin,
      );
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการเชื่อมต่อ: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  
  void _navigateBasedOnRole() {
    if (appUserData['role'] == 'admin') {
      Navigator.pushReplacement(
        context,
        createModernRoute(const AdminConsoleDashboard()),
      );
    } else if (appUserData['firstName'].toString().trim().isEmpty) {
      Navigator.pushReplacement(
        context,
        createModernRoute(const RegisterProfilePage()),
      );
    } else {
      Navigator.pushReplacement(
        context,
        createModernRoute(const MainDashboard(initialIndex: 0)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/logo_faculty.png',
                      width: 90,
                      height: 90,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1B5E20).withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.school, size: 48, color: Color(0xFF1B5E20)),
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'ระบบสารสนเทศบุคลากรระดับคณะ',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'มหาวิทยาลัยราชภัฏชัยภูมิ',
                      style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 24),
                    const Divider(height: 1),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF0F172A),
                        elevation: 0,
                        side: BorderSide(color: Colors.grey.shade300),
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1B5E20)),
                            )
                          : const Icon(Icons.account_circle_outlined, color: Color(0xFF1B5E20), size: 20),
                      label: Text(
                        isLoading ? 'กำลังโหลดข้อมูล...' : 'เข้าสู่ระบบด้วย Google (@cpru.ac.th)',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: isLoading ? null : _signInWithGoogle,
                    ),
                    const SizedBox(height: 20),
                    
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

class MainDashboard extends StatefulWidget {
  final int initialIndex;
  const MainDashboard({super.key, this.initialIndex = 0});

  @override
  State<MainDashboard> createState() => _MainDashboardState();
}

class _MainDashboardState extends State<MainDashboard> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
  }

  Future<void> _submitRequestToDb(Map<String, dynamic> req) async {
    try {
      final nowStr = DateTime.now().toIso8601String();

      final Map<String, dynamic> sanitizedSigners = {};
      final rawSigners = req['signers'];
      if (rawSigners is Map) {
        rawSigners.forEach((k, v) {
          sanitizedSigners[k.toString()] = v;
        });
      }

      final bool isExpClaim = req['isExpenseClaim'] == true || req['is_expense_claim'] == true;

      final insertData = {
        'id': req['id'],
        'user_id': req['user_id'] ?? appUserData['employeeId'],
        'full_name': req['fullName'] ?? req['full_name'],
        'faculty': req['faculty'],
        'department': req['department'] ?? appUserData['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์',
        'position': getHighestPosition(req['position'], appUserData['positions']),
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
        'route_map_url': req['routeMapUrl'] ?? req['route_map_url'] ?? '',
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
      localItem['isTrip'] = req['isTrip'] ?? req['is_trip'] ?? false;
      localItem['isVacation'] = req['isVacation'] ?? req['is_vacation'] ?? false;
      localItem['isExpenseClaim'] = isExpClaim;
      localItem['is_expense_claim'] = isExpClaim;

      globalLeaveRequests.removeWhere((item) => item['id'] == req['id']);
      globalLeaveRequests.insert(0, localItem);

      await SupabaseDataService.fetchAllLeaveRequests();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการส่งข้อมูล: $e', isError: true);
    }
  }

  Widget _buildDrawerItem({
    required IconData icon,
    required String title,
    required int index,
    Color? color,
  }) {
    final isSelected = _currentIndex == index;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFFE8F5E9) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: ListTile(
        leading: Icon(icon, color: isSelected ? const Color(0xFF1B5E20) : (color ?? Colors.grey.shade700)),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? const Color(0xFF1B5E20) : const Color(0xFF0F172A),
          ),
        ),
        trailing: isSelected ? const Icon(Icons.check_circle, color: Color(0xFF1B5E20), size: 18) : null,
        onTap: () {
          Navigator.pop(context);
          setState(() => _currentIndex = index);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isAdmin = (appUserData['role'] ?? '').toString() == 'admin';
    final userFullName = '${appUserData['title'] ?? ''} ${appUserData['firstName'] ?? ''} ${appUserData['lastName'] ?? ''}'.trim();
    final userRole = (appUserData['role'] ?? 'อาจารย์').toString();

    final List<Widget> pages = [
      DashboardOverviewTab(
        currentRole: userRole,
        onSubmitRequest: _submitRequestToDb,
        onNavigate: (index) => setState(() => _currentIndex = index),
        onRoleChanged: (newRole) async {
          setState(() => appUserData['role'] = newRole);
          try {
            await supabase.from('profiles').update({'role': newRole}).eq('id', appUserData['employeeId']);
          } catch (_) {}
          if (mounted) {
            showAppSnackBar(context, message: 'สลับสิทธิ์การทดสอบเป็น "$newRole" เรียบร้อยแล้ว');
          }
        },
      ),
      ProfileViewTab(
        profile: appUserData,
        onRoleChanged: (newRole) async {
          setState(() => appUserData['role'] = newRole);
          await supabase.from('profiles').update({'role': newRole}).eq('id', appUserData['employeeId']);
        },
      ),
      LeaveManagementTab(profile: appUserData, stats: appLeaveStats),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1B5E20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 4),
                      ],
                    ),
                    child: Image.asset(
                      'assets/logo_faculty.png',
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return const Center(
                          child: Text(
                            'CPRU',
                            style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1B5E20), fontSize: 10),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'ระบบสารสนเทศบุคลากรระดับคณะ',
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 0.2),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'มหาวิทยาลัยราชภัฏชัยภูมิ',
                          style: TextStyle(fontSize: 11, color: Colors.green.shade100),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Builder(
                    builder: (scaffoldContext) => IconButton(
                      icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 28),
                      tooltip: 'เมนูระบบ',
                      onPressed: () => Scaffold.of(scaffoldContext).openEndDrawer(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      endDrawer: buildAppDrawer(context, userFullName, userRole, isAdmin, _buildDrawerItem),
      body: pages[_currentIndex],
    );
  }
}

Widget buildAppDrawer(
  BuildContext context,
  String userFullName,
  String userRole,
  bool isAdmin,
  Widget Function({required IconData icon, required String title, required int index, Color? color}) buildDrawerItem,
) {
  return Drawer(
    backgroundColor: Colors.white,
    child: SafeArea(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Builder(
                  builder: (context) {
                    final img1 = appUserData['profileImage1Bytes'];
                    final img2 = appUserData['profileImage2Bytes'];
                    final String img1Url = (appUserData['profileImage1Url'] ?? '').toString();
                    final String img2Url = (appUserData['profileImage2Url'] ?? '').toString();

                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: 'รูปชุดขาว',
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: CircleAvatar(
                              radius: 28,
                              backgroundColor: Colors.white,
                              backgroundImage: img1 != null
                                  ? MemoryImage(img1)
                                  : (img1Url.isNotEmpty ? NetworkImage(img1Url) as ImageProvider : null),
                              child: (img1 == null && img1Url.isEmpty)
                                  ? const Icon(Icons.person, size: 28, color: Color(0xFF1B5E20))
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Tooltip(
                          message: 'รูปชุดสูท',
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: CircleAvatar(
                              radius: 28,
                              backgroundColor: Colors.white,
                              backgroundImage: img2 != null
                                  ? MemoryImage(img2)
                                  : (img2Url.isNotEmpty ? NetworkImage(img2Url) as ImageProvider : null),
                              child: (img2 == null && img2Url.isEmpty)
                                  ? const Icon(Icons.person_outline, size: 28, color: Color(0xFF1B5E20))
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  userFullName.isNotEmpty ? userFullName : 'ผู้ใช้งานระบบ',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade300,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'สิทธิ์: $userRole',
                    style: const TextStyle(color: Colors.black87, fontSize: 10.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                buildDrawerItem(
                  icon: Icons.dashboard_rounded,
                  title: 'แดชบอร์ดสถิติภาพรวม',
                  index: 0,
                ),
                buildDrawerItem(
                  icon: Icons.person_rounded,
                  title: 'ข้อมูลโปรไฟล์ส่วนตัว',
                  index: 1,
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  child: ListTile(
                    leading: const Icon(Icons.school_rounded, color: Colors.blueGrey),
                    title: const Text('ประวัติและผลงานวิชาการ (CV)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: Color(0xFF0F172A))),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        createModernRoute(PortfolioManagementPage(profile: appUserData)),
                      );
                    },
                  ),
                ),
                buildDrawerItem(
                  icon: Icons.assignment_rounded,
                  title: 'ระบบการลาและไปราชการ',
                  index: 2,
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  child: ListTile(
                    leading: const Icon(Icons.open_in_new_rounded, color: Color(0xFF0F766E)),
                    title: const Text('สวัสดิการ (กองทุน)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                    onTap: () async {
                      Navigator.pop(context);
                      final Uri url = Uri.parse('https://hr.cpru.ac.th/fund/');
                      await launchUrl(url, mode: LaunchMode.externalApplication);
                    },
                  ),
                ),
                if (isAdmin) ...[
                  const Divider(height: 18),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    child: ListTile(
                      leading: const Icon(Icons.admin_panel_settings_rounded, color: Colors.indigo),
                      title: const Text('Admin Console', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.indigo)),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(context, createModernRoute(const AdminConsoleDashboard()));
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),

          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.power_settings_new_rounded, color: Colors.red),
            title: const Text('ออกจากระบบ', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 14)),
            onTap: () async {
              await supabase.auth.signOut();
              if (context.mounted) {
                Navigator.pushReplacement(
                  context,
                  createModernRoute(const MockLoginPage()),
                );
              }
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class DashboardOverviewTab extends StatefulWidget {
  final String currentRole;
  final Future<void> Function(Map<String, dynamic>) onSubmitRequest;
  final Function(int) onNavigate;
  final ValueChanged<String> onRoleChanged;

  const DashboardOverviewTab({
    super.key,
    required this.currentRole,
    required this.onSubmitRequest,
    required this.onNavigate,
    required this.onRoleChanged,
  });

  @override
  State<DashboardOverviewTab> createState() => _DashboardOverviewTabState();
}

class _DashboardOverviewTabState extends State<DashboardOverviewTab> {
  List<Map<String, dynamic>> _personnelList = [];

  String _selectedTimeFilter = 'ปีนี้';

  DateTime? _customStartDate;
  DateTime? _customEndDate;

  final List<String> _timeFilterOptions = [
    'วันนี้',
    'สัปดาห์นี้',
    'เดือนนี้',
    'ปีนี้',
    'กำหนดเวลาเอง',
  ];

  @override
  void initState() {
    super.initState();
    _fetchDashboardData();
  }

  Future<void> _fetchDashboardData() async {
    try {
      final res = await supabase.from('profiles').select();
      if (mounted) {
        setState(() {
          _personnelList = List<Map<String, dynamic>>.from(res);
        });
      }
    } catch (_) {}
  }

  DateTime? _getRequestDate(Map<String, dynamic> r) {
    if (r['created_at'] != null && r['created_at'].toString().isNotEmpty) {
      final dt = DateTime.tryParse(r['created_at'].toString());
      if (dt != null) return dt;
    }
    final s = (r['start'] ?? r['start_date'] ?? '').toString();
    return parseThaiDate(s);
  }

  bool _filterByTime(Map<String, dynamic> r) {
    final dt = _getRequestDate(r);
    if (dt == null) return true;

    final now = DateTime.now();

    if (_selectedTimeFilter == 'วันนี้') {
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    } else if (_selectedTimeFilter == 'สัปดาห์นี้') {
      final monday = now.subtract(Duration(days: now.weekday - 1));
      final startOfWeek = DateTime(monday.year, monday.month, monday.day);
      return dt.isAfter(startOfWeek.subtract(const Duration(seconds: 1)));
    } else if (_selectedTimeFilter == 'เดือนนี้') {
      return dt.year == now.year && dt.month == now.month;
    } else if (_selectedTimeFilter == 'ปีนี้') {
      return dt.year == now.year;
    } else if (_selectedTimeFilter == 'กำหนดเวลาเอง') {
      if (_customStartDate != null) {
        final startBoundary = DateTime(_customStartDate!.year, _customStartDate!.month, _customStartDate!.day);
        if (dt.isBefore(startBoundary)) return false;
      }
      if (_customEndDate != null) {
        final endBoundary = DateTime(_customEndDate!.year, _customEndDate!.month, _customEndDate!.day, 23, 59, 59);
        if (dt.isAfter(endBoundary)) return false;
      }
      return true;
    }
    return true;
  }

  Widget _buildGeneralActionCard({
    required String title,
    required String value,
    String? subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color), overflow: TextOverflow.ellipsis),
                      if (subtitle != null) ...[
                        const SizedBox(height: 1),
                        Text(subtitle, style: TextStyle(fontSize: 10, color: Colors.grey.shade500), overflow: TextOverflow.ellipsis),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, size: 16, color: Colors.grey.shade400),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExecutiveActionCard({
    required String title,
    required String desc,
    required String badgeText,
    required IconData icon,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: accentColor.withValues(alpha: 0.12),
                  child: Icon(icon, color: accentColor, size: 24),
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
                              title,
                              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: accentColor),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text('สิทธิ์พิเศษ', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(desc, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600), overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    badgeText,
                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.arrow_forward_ios_rounded, size: 14, color: accentColor),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDonutChartCard({
    required String title,
    required IconData icon,
    required Color accentColor,
    required Map<String, num> dataMap,
    required List<Color> colorPalette,
    String unit = 'รายการ',
  }) {
    final double total = dataMap.values.fold(0.0, (sum, count) => sum + count.toDouble());
    final List<double> percentages = dataMap.values.map((count) {
      return total > 0 ? (count.toDouble() / total) : 0.0;
    }).toList();

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: accentColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const Divider(height: 18),
            Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(100, 100),
                      painter: _DonutPainter(percentages: percentages, colors: colorPalette),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          total >= 1000 ? '${(total / 1000).toStringAsFixed(1)}k' : '${total.toInt()}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF0F172A)),
                        ),
                        Text(unit, style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    children: dataMap.entries.toList().asMap().entries.map((entry) {
                      final idx = entry.key;
                      final label = entry.value.key;
                      final count = entry.value.value;
                      final percent = total > 0 ? (count / total * 100) : 0.0;
                      final color = colorPalette[idx % colorPalette.length];

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.5),
                        child: Row(
                          children: [
                            Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(label, style: const TextStyle(fontSize: 11.5, color: Color(0xFF334155)), overflow: TextOverflow.ellipsis),
                            ),
                            Text(
                              count is double ? count.toStringAsFixed(0) : '$count',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: percent > 0 ? color.withValues(alpha: 0.1) : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text('${percent.toStringAsFixed(1)}%', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: percent > 0 ? color : Colors.grey)),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWrapResponsiveCards(List<Widget> cards) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        int itemsPerRow = 5;
        if (totalWidth < 480) {
          itemsPerRow = 1;
        } else if (totalWidth < 740) {
          itemsPerRow = 2;
        } else if (totalWidth < 980) {
          itemsPerRow = 3;
        }

        const double spacing = 10;
        final double itemWidth = (totalWidth - (spacing * (itemsPerRow - 1))) / itemsPerRow;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards.map((c) => SizedBox(width: itemWidth, child: c)).toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _personnelList.isNotEmpty ? _personnelList : [appUserData];
    final String myFullName = '${appUserData['title'] ?? ''} ${appUserData['firstName'] ?? ''} ${appUserData['lastName'] ?? ''}'.trim();
    final String myEmpId = (appUserData['employeeId'] ?? appUserData['id'] ?? '').toString();

    final myAllRequests = globalLeaveRequests.where((req) {
      final reqFullName = (req['fullName'] ?? req['full_name'] ?? '').toString().trim();
      final reqUserId = (req['user_id'] ?? req['userId'] ?? '').toString();
      return (reqFullName.isNotEmpty && reqFullName == myFullName) || (reqUserId.isNotEmpty && reqUserId == myEmpId);
    }).toList();

    final myFilteredRequests = myAllRequests.where(_filterByTime).toList();

    final int accum = appLeaveStats['vacation_accumulated'] ?? 0;
    final int quota = appLeaveStats['vacation_quota'] ?? 10;
    final int used = appLeaveStats['vacation_used'] ?? 0;
    final int vacationRemaining = (accum + quota) - used;
    final int sickDays = appLeaveStats['sick_days'] ?? 0;

    final int myPendingCount = myFilteredRequests.where((r) => r['status'] == 'กำลังดำเนินการ').length;
    final int myApprovedCount = myFilteredRequests.where((r) => r['status'] == 'อนุมัติเรียบร้อย').length;
    final int myRejectedCount = myFilteredRequests.where((r) => r['status'] == 'ไม่อนุมัติ' || r['status'] == 'ยกเลิกแล้ว').length;

    final int myVacationReqs = myFilteredRequests.where((r) => r['isVacation'] == true || r['is_vacation'] == true).length;
    final int mySickReqs = myFilteredRequests.where((r) => r['category'] == 'ลาป่วย').length;
    final int myPersonalReqs = myFilteredRequests.where((r) => r['category'] == 'ลากิจส่วนตัว').length;
    final int myTripReqs = myFilteredRequests.where((r) => r['isTrip'] == true || r['is_trip'] == true).length;

    final Map<String, num> myStatusChartMap = {
      'อนุมัติเรียบร้อย': myApprovedCount,
      'รอพิจารณา': myPendingCount,
      'ไม่อนุมัติ/ยกเลิก': myRejectedCount,
    };

    final Map<String, num> myCategoryChartMap = {
      'ไปราชการ': myTripReqs,
      'ลาพักผ่อน': myVacationReqs,
      'ลาป่วย': mySickReqs,
      'ลากิจส่วนตัว': myPersonalReqs,
    };

    final Map<String, num> myVacationQuotaChartMap = {
      'ใช้ไปแล้ว': used,
      'คงเหลือ': vacationRemaining > 0 ? vacationRemaining : 0,
    };

    final Map<String, num> facultyTypeMap = {'ข้าราชการ': 0, 'พนักงานประจำมหาวิทยาลัย': 0, 'พนักงานอัตราจ้าง': 0};
    for (final p in list) {
      final t = (p['type'] ?? '').toString();
      if (t.contains('อัตราจ้าง')) {
        facultyTypeMap['พนักงานอัตราจ้าง'] = (facultyTypeMap['พนักงานอัตราจ้าง'] ?? 0) + 1;
      } else if (t.contains('มหาวิทยาลัย') || t.contains('มหาลัย')) {
        facultyTypeMap['พนักงานประจำมหาวิทยาลัย'] = (facultyTypeMap['พนักงานประจำมหาวิทยาลัย'] ?? 0) + 1;
      } else {
        facultyTypeMap['ข้าราชการ'] = (facultyTypeMap['ข้าราชการ'] ?? 0) + 1;
      }
    }

    final Map<String, num> facultyTrackMap = {'อาจารย์ผู้สอน': 0, 'อาจารย์สายสนับสนุน': 0};
    for (final p in list) {
      final tr = (p['academicTrack'] ?? p['academic_track'] ?? '').toString();
      if (tr.contains('สนับสนุน')) {
        facultyTrackMap['อาจารย์สายสนับสนุน'] = (facultyTrackMap['อาจารย์สายสนับสนุน'] ?? 0) + 1;
      } else {
        facultyTrackMap['อาจารย์ผู้สอน'] = (facultyTrackMap['อาจารย์ผู้สอน'] ?? 0) + 1;
      }
    }

    final Map<String, num> facultyPosMap = {
      'อาจารย์': 0,
      'ผู้ช่วยศาสตราจารย์': 0,
      'รองศาสตราจารย์': 0,
      'ศาสตราจารย์': 0,
      'คณบดี': 0,
      'รองคณบดี': 0,
      'ผู้ช่วยคณบดี': 0,
      'ประธานสาขาวิชา': 0,
      'เจ้าหน้าที่บริหารงานทั่วไป': 0,
    };
    for (final p in list) {
      List<String> userPositions = [];
      if (p['positions'] is List && (p['positions'] as List).isNotEmpty) {
        userPositions = (p['positions'] as List).map((e) => e.toString().trim()).toList();
      } else {
        final rawPos = (p['position'] ?? 'อาจารย์').toString();
        userPositions = rawPos.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      }
      for (final posItem in userPositions) {
        final pos = posItem.replaceAll(' ดร.', '').replaceAll('ดร.', '').trim();
        if (facultyPosMap.containsKey(pos)) {
          facultyPosMap[pos] = (facultyPosMap[pos] ?? 0) + 1;
        }
      }
    }

    final Map<String, num> facultyBudgetMap = {
      'งบประมาณแผ่นดิน': 0,
      'งบประมาณรายได้': 0,
    };
    for (final p in list) {
      final t = (p['type'] ?? '').toString();
      if (t.contains('รายได้')) {
        facultyBudgetMap['งบประมาณรายได้'] = (facultyBudgetMap['งบประมาณรายได้'] ?? 0) + 1;
      } else {
        facultyBudgetMap['งบประมาณแผ่นดิน'] = (facultyBudgetMap['งบประมาณแผ่นดิน'] ?? 0) + 1;
      }
    }

    final Map<String, num> facultyDeptMap = {
      for (final d in kFacultyDepartments) d: 0,
    };
    for (final p in list) {
      final d = (p['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์').toString().trim();
      if (facultyDeptMap.containsKey(d)) {
        facultyDeptMap[d] = (facultyDeptMap[d] ?? 0) + 1;
      } else if (d.isNotEmpty) {
        facultyDeptMap[d] = (facultyDeptMap[d] ?? 0) + 1;
      }
    }

    final bool canApprove = widget.currentRole != 'อาจารย์';
    final int roleStageGeneral = widget.currentRole == 'เจ้าหน้าที่'
        ? 0
        : (widget.currentRole == 'ประธานสาขาวิชา' || widget.currentRole == 'ประธานสาขา' || widget.currentRole == 'ผู้ช่วยคณบดี'
            ? 1
            : (widget.currentRole == 'รองคณบดี' ? 2 : (widget.currentRole == 'คณบดี' ? 3 : -1)));

    final int pendingForMeCount = globalLeaveRequests.where((r) {
      if (r['status'] != 'กำลังดำเนินการ') return false;
      if (widget.currentRole == 'admin') return true;
      final bool isTrip = r['isTrip'] == true || r['is_trip'] == true;
      if (isTrip) {
        return widget.currentRole == 'เจ้าหน้าที่';
      }
      final currentStage = r['currentStage'] ?? r['current_stage'] ?? 0;
      return currentStage == roleStageGeneral;
    }).length;

    final approvedByMeList = globalLeaveRequests.where((r) {
      final status = (r['status'] ?? '').toString();
      final int currentStage = int.tryParse((r['currentStage'] ?? r['current_stage'] ?? 0).toString()) ?? 0;
      if (widget.currentRole == 'admin' && status != 'กำลังดำเนินการ') return true;
      if (widget.currentRole == 'เจ้าหน้าที่' && (currentStage > 0 || status != 'กำลังดำเนินการ')) return true;

      final signers = r['signers'] as Map<dynamic, dynamic>? ?? {};
      return signers.containsKey(roleStageGeneral.toString()) || signers.containsKey(roleStageGeneral);
    }).toList();

    final int approvedByMeCount = approvedByMeList.length;

    final List<Widget> generalActionCards = [
      _buildGeneralActionCard(
        title: 'ไปราชการ (ไม่เบิกงบ)',
        value: 'ยื่นคำขอ',
        subtitle: 'แบบ CPRU-001',
        icon: Icons.flight_takeoff_rounded,
        color: const Color(0xFF1D4ED8),
        onTap: () {
          Navigator.push(
            context,
            createModernRoute(OfficialTripPage(
              profile: appUserData,
              stats: appLeaveStats,
              isWithExpense: false,
              onSubmit: widget.onSubmitRequest,
            )),
          ).then((_) => _fetchDashboardData());
        },
      ),
      _buildGeneralActionCard(
        title: 'ไปราชการ (เบิกงบ)',
        value: 'ยื่นคำขอ',
        subtitle: 'แบบ CPRU-001',
        icon: Icons.monetization_on_outlined,
        color: const Color(0xFF15803D),
        onTap: () {
          Navigator.push(
            context,
            createModernRoute(OfficialTripPage(
              profile: appUserData,
              stats: appLeaveStats,
              isWithExpense: true,
              onSubmit: widget.onSubmitRequest,
            )),
          ).then((_) => _fetchDashboardData());
        },
      ),
      _buildGeneralActionCard(
        title: 'แบบใบลาป่วย ลากิจ',
        value: 'ยื่นใบลา',
        subtitle: 'ป่วยสะสม $sickDays วัน',
        icon: Icons.sick_outlined,
        color: Colors.orange.shade800,
        onTap: () {
          Navigator.push(
            context,
            createModernRoute(SickOrPersonalLeavePage(
              profile: appUserData,
              stats: appLeaveStats,
              initialCategory: 'ลาป่วย',
              onSubmit: widget.onSubmitRequest,
            )),
          ).then((_) => _fetchDashboardData());
        },
      ),
      _buildGeneralActionCard(
        title: 'แบบใบลาพักผ่อน',
        value: 'คงเหลือ $vacationRemaining วัน',
        subtitle: 'ลาพักผ่อนประจำปี',
        icon: Icons.beach_access_rounded,
        color: Colors.teal.shade800,
        onTap: () {
          Navigator.push(
            context,
            createModernRoute(VacationLeavePage(
              profile: appUserData,
              stats: appLeaveStats,
              onSubmit: widget.onSubmitRequest,
            )),
          ).then((_) => _fetchDashboardData());
        },
      ),
      _buildGeneralActionCard(
        title: 'ติดตามสถานะคำร้อง',
        value: '${myAllRequests.length} รายการ',
        subtitle: 'ประวัติคำขอของฉัน',
        icon: Icons.history_edu_rounded,
        color: Colors.blueGrey.shade800,
        onTap: () {
          Navigator.push(
            context,
            createModernRoute(MyLeaveHistoryPage(
              profile: appUserData,
              stats: appLeaveStats,
              history: myAllRequests,
              getStageName: (stage, {bool isTrip = false}) {
                if (isTrip) {
                  switch (stage) {
                    case 0: return 'รอเจ้าหน้าที่ตรวจสอบ/พิมพ์เอกสาร';
                    case 1: return 'ส่งต่อลำดับที่ 1: รอคณบดีให้ความเห็นชอบ';
                    case 2: return 'ส่งต่อลำดับที่ 2: คณบดีเห็นชอบแล้ว (รออธิการบดีอนุมัติ)';
                    case 4: return 'อนุมัติเรียบร้อย (เสร็จสมบูรณ์)';
                    case 5: return 'ไม่อนุมัติ / ยกเลิก';
                    default: return '-';
                  }
                }
                switch (stage) {
                  case 0: return 'รอเจ้าหน้าที่ตรวจสอบเอกสาร';
                  case 1: return 'ส่งต่อลำดับที่ 1: รอประธานสาขาวิชา / ผู้ช่วยคณบดี พิจารณา';
                  case 2: return 'ส่งต่อลำดับที่ 2: รอรองคณบดี พิจารณากลั่นกรอง';
                  case 3: return 'ส่งต่อลำดับที่ 3: รอคณบดี พิจารณาอนุมัติ';
                  case 4: return 'อนุมัติเรียบร้อย (ครบทุกขั้นตอน)';
                  case 5: return 'ไม่อนุมัติ / ยกเลิก';
                  default: return '-';
                }
              },
              onRefresh: () => setState(() {}),
            )),
          ).then((_) => _fetchDashboardData());
        },
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFF1B5E20).withValues(alpha: 0.18), blurRadius: 8, offset: const Offset(0, 3)),
                  ],
                ),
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
                                'แดชบอร์ดสารสนเทศบุคลากร • $myFullName',
                                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: Colors.white),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text('คณะศิลปศาสตร์และวิทยาศาสตร์ • มหาวิทยาลัยราชภัฏชัยภูมิ', style: TextStyle(fontSize: 11.5, color: Colors.green.shade100)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
                          child: const Row(
                            children: [
                              Icon(Icons.query_stats_rounded, color: Colors.white, size: 16),
                              SizedBox(width: 4),
                              Text('Statistics Dashboard', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ],
                    ),

                  ],
                ),
              ),
              const SizedBox(height: 18),

              if (canApprove) ...[
                Row(
                  children: [
                    const Icon(Icons.verified_user_rounded, size: 20, color: Color(0xFFB45309)),
                    const SizedBox(width: 8),
                    Text(
                      'เมนูการพิจารณาอนุมัติและจัดการ (${widget.currentRole})',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = constraints.maxWidth < 640;
                    final card1 = _buildExecutiveActionCard(
                      title: widget.currentRole == 'เจ้าหน้าที่' ? 'ตรวจสอบและจัดการคำขอ' : 'พิจารณาอนุมัติคำขอ',
                      desc: widget.currentRole == 'เจ้าหน้าที่' ? 'ตรวจเอกสาร แก้ไขงบ พิมพ์เสนอ และยืนยันความคืบหน้า' : 'ลงนามพิจารณาอนุมัติคำร้องตามลำดับสายงาน',
                      badgeText: '$pendingForMeCount รายการ',
                      icon: widget.currentRole == 'เจ้าหน้าที่' ? Icons.pending_actions_outlined : Icons.verified_user_rounded,
                      accentColor: const Color(0xFFB45309),
                      onTap: () {
                        Navigator.push(
                          context,
                          createModernRoute(LeaveApprovalPage(
                            profile: appUserData,
                            stats: appLeaveStats,
                            userRole: widget.currentRole,
                            getStageName: (stage, {bool isTrip = false}) {
                              if (isTrip) {
                                switch (stage) {
                                  case 0: return 'รอเจ้าหน้าที่ตรวจสอบ/พิมพ์เอกสาร';
                                  case 1: return 'ส่งต่อลำดับที่ 1: รอคณบดีให้ความเห็นชอบ';
                                  case 2: return 'ส่งต่อลำดับที่ 2: คณบดีเห็นชอบแล้ว (รออธิการบดีอนุมัติ)';
                                  case 4: return 'อนุมัติเรียบร้อย (เสร็จสมบูรณ์)';
                                  case 5: return 'ไม่อนุมัติ / ยกเลิก';
                                  default: return '-';
                                }
                              }
                              switch (stage) {
                                case 0: return 'รอเจ้าหน้าที่ตรวจสอบเอกสาร';
                                case 1: return 'ส่งต่อลำดับที่ 1: รอประธานสาขาวิชา / ผู้ช่วยคณบดี พิจารณา';
                                case 2: return 'ส่งต่อลำดับที่ 2: รอรองคณบดี พิจารณากลั่นกรอง';
                                case 3: return 'ส่งต่อลำดับที่ 3: รอคณบดี พิจารณาอนุมัติ';
                                case 4: return 'อนุมัติเรียบร้อย (ครบทุกขั้นตอน)';
                                case 5: return 'ไม่อนุมัติ / ยกเลิก';
                                default: return '-';
                              }
                            },
                            getRoleStage: (role, {bool isTrip = false}) {
                              if (role == 'admin') return 99;
                              if (isTrip) return role == 'เจ้าหน้าที่' ? 0 : -1;
                              if (role == 'เจ้าหน้าที่') return 0;
                              if (role == 'ประธานสาขาวิชา' || role == 'ประธานสาขา' || role == 'ผู้ช่วยคณบดี') return 1;
                              if (role == 'รองคณบดี') return 2;
                              if (role == 'คณบดี') return 3;
                              return -1;
                            },
                            onActionDone: () => setState(() {}),
                          )),
                        ).then((_) => _fetchDashboardData());
                      },
                    );

                    final card2 = _buildExecutiveActionCard(
                      title: 'ประวัติการลงนามอนุมัติ',
                      desc: 'ดูรายการคำร้องและบันทึกข้อความที่ท่านเคยลงนามแล้ว',
                      badgeText: '$approvedByMeCount รายการ',
                      icon: Icons.fact_check_rounded,
                      accentColor: const Color(0xFF0F766E),
                      onTap: () {
                        final approvedList = approvedByMeList;

                        Navigator.push(
                          context,
                          createModernRoute(ApprovalHistoryPage(
                            profile: appUserData,
                            stats: appLeaveStats,
                            approvedList: approvedList,
                          )),
                        ).then((_) => _fetchDashboardData());
                      },
                    );

                    if (isNarrow) {
                      return Column(children: [card1, const SizedBox(height: 10), card2]);
                    }
                    return Row(children: [Expanded(child: card1), const SizedBox(width: 12), Expanded(child: card2)]);
                  },
                ),
                const SizedBox(height: 18),
              ],

              Row(
                children: [
                  const Icon(Icons.widgets_outlined, size: 18, color: Color(0xFF1B5E20)),
                  const SizedBox(width: 6),
                  const Text('เมนูยื่นคำขอและติดตามสถานะ', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                ],
              ),
              const SizedBox(height: 8),
              _buildWrapResponsiveCards(generalActionCards),
              const SizedBox(height: 20),

              Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.person_pin_circle_outlined, color: Color(0xFF1B5E20), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ส่วนที่ 1: สถิติคำร้องและสิทธิวันลาของฉัน ($myFullName)',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 18),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 640;
                          final filterChips = Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _timeFilterOptions.map((opt) {
                              final isSelected = _selectedTimeFilter == opt;
                              return ChoiceChip(
                                label: Text(opt),
                                selected: isSelected,
                                selectedColor: const Color(0xFF1B5E20),
                                labelStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  color: isSelected ? Colors.white : Colors.black87,
                                ),
                                onSelected: (val) {
                                  if (val) {
                                    setState(() {
                                      _selectedTimeFilter = opt;
                                    });
                                  }
                                },
                              );
                            }).toList(),
                          );

                          if (isNarrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('เลือกช่วงเวลาที่แสดง:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                                const SizedBox(height: 6),
                                filterChips,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 6),
                                child: Text('ช่วงเวลา:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: filterChips),
                            ],
                          );
                        },
                      ),

                      if (_selectedTimeFilter == 'กำหนดเวลาเอง') ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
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
                                  Text('ระบุช่วงวันที่ต้องการดูสถิติ (เลือก 2 ช่อง):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
                                ],
                              ),
                              const SizedBox(height: 10),
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final isSmall = constraints.maxWidth < 540;

                                  final startBtn = OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 46),
                                      backgroundColor: Colors.white,
                                      side: BorderSide(color: _customStartDate != null ? const Color(0xFF1B5E20) : Colors.grey.shade300),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    icon: const Icon(Icons.calendar_today, size: 16, color: Color(0xFF1B5E20)),
                                    label: Text(
                                      _customStartDate == null ? 'ตั้งแต่วันที่ *' : 'ตั้งแต่: ${formatThaiDate(_customStartDate)}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: _customStartDate != null ? FontWeight.bold : FontWeight.normal,
                                        color: const Color(0xFF0F172A),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onPressed: () async {
                                      final picked = await showDatePicker(
                                        context: context,
                                        initialDate: _customStartDate ?? DateTime.now(),
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2035),
                                      );
                                      if (picked != null) {
                                        setState(() => _customStartDate = picked);
                                      }
                                    },
                                  );

                                  final endBtn = OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 46),
                                      backgroundColor: Colors.white,
                                      side: BorderSide(color: _customEndDate != null ? const Color(0xFF1B5E20) : Colors.grey.shade300),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    icon: const Icon(Icons.event, size: 16, color: Color(0xFF1B5E20)),
                                    label: Text(
                                      _customEndDate == null ? 'ถึงวันที่ *' : 'ถึง: ${formatThaiDate(_customEndDate)}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: _customEndDate != null ? FontWeight.bold : FontWeight.normal,
                                        color: const Color(0xFF0F172A),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onPressed: () async {
                                      final picked = await showDatePicker(
                                        context: context,
                                        initialDate: _customEndDate ?? (_customStartDate ?? DateTime.now()),
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2035),
                                      );
                                      if (picked != null) {
                                        setState(() => _customEndDate = picked);
                                      }
                                    },
                                  );

                                  final clearBtn = (_customStartDate != null || _customEndDate != null)
                                      ? TextButton.icon(
                                          icon: const Icon(Icons.clear, size: 16, color: Colors.red),
                                          label: const Text('ล้างวันที่', style: TextStyle(color: Colors.red, fontSize: 12)),
                                          onPressed: () {
                                            setState(() {
                                              _customStartDate = null;
                                              _customEndDate = null;
                                            });
                                          },
                                        )
                                      : const SizedBox();

                                  if (isSmall) {
                                    return Column(
                                      children: [
                                        SizedBox(width: double.infinity, child: startBtn),
                                        const SizedBox(height: 8),
                                        SizedBox(width: double.infinity, child: endBtn),
                                        if (_customStartDate != null || _customEndDate != null) ...[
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
                                      if (_customStartDate != null || _customEndDate != null) ...[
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
                      const SizedBox(height: 14),

                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final col1 = _buildInlineStat('คำขอทั้งหมด', '${myFilteredRequests.length} รายการ', Icons.folder_open, Colors.indigo);
                            final col2 = _buildInlineStat('อนุมัติเรียบร้อย', '$myApprovedCount รายการ', Icons.check_circle_outline, const Color(0xFF1B5E20));
                            final col3 = _buildInlineStat('รอพิจารณา', '$myPendingCount รายการ', Icons.hourglass_top, Colors.orange.shade800);

                            return Row(
                              children: [
                                Expanded(child: col1),
                                Container(width: 1, height: 32, color: Colors.grey.shade300),
                                Expanded(child: col2),
                                Container(width: 1, height: 32, color: Colors.grey.shade300),
                                Expanded(child: col3),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              LayoutBuilder(
                builder: (context, constraints) {
                  final isNarrow = constraints.maxWidth < 780;

                  final chart1 = _buildDonutChartCard(
                    title: '1. สถานะคำร้องของฉัน (${_selectedTimeFilter == 'กำหนดเวลาเอง' && _customStartDate != null && _customEndDate != null ? '${formatThaiDate(_customStartDate)} - ${formatThaiDate(_customEndDate)}' : _selectedTimeFilter})',
                    icon: Icons.pie_chart_outline,
                    accentColor: const Color(0xFF1B5E20),
                    dataMap: myStatusChartMap,
                    colorPalette: const [Color(0xFF1B5E20), Color(0xFFD97706), Color(0xFFDC2626)],
                    unit: 'รายการ',
                  );

                  final chart2 = _buildDonutChartCard(
                    title: '2. ประเภทการลา/ไปราชการของฉัน',
                    icon: Icons.category_outlined,
                    accentColor: const Color(0xFF1D4ED8),
                    dataMap: myCategoryChartMap,
                    colorPalette: const [Color(0xFF1D4ED8), Color(0xFF0D9488), Color(0xFFEA580C), Color(0xFF2563EB)],
                    unit: 'รายการ',
                  );

                  final chart3 = _buildDonutChartCard(
                    title: '3. สัดส่วนการใช้วันลาพักผ่อน',
                    icon: Icons.beach_access_outlined,
                    accentColor: Colors.teal.shade800,
                    dataMap: myVacationQuotaChartMap,
                    colorPalette: const [Color(0xFF0D9488), Color(0xFF10B981)],
                    unit: 'วัน',
                  );

                  if (isNarrow) {
                    return Column(children: [chart1, const SizedBox(height: 12), chart2, const SizedBox(height: 12), chart3]);
                  }
                  return Column(
                    children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: chart1), const SizedBox(width: 14), Expanded(child: chart2)]),
                      const SizedBox(height: 14),
                      chart3,
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),

              Row(
                children: [
                  const Icon(Icons.account_balance_outlined, size: 20, color: Color(0xFF1B5E20)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'ส่วนที่ 2: สถิติภาพรวมโครงสร้างบุคลากรของคณะศิลปศาสตร์และวิทยาศาสตร์',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('ข้อมูลสรุปจำแนก 5 มิติของบุคลากรทั้งหมดในคณะตามฐานข้อมูลระบบ', style: TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 14),

              LayoutBuilder(
                builder: (context, constraints) {
                  final isNarrow = constraints.maxWidth < 780;

                  final facultyChart1 = _buildDonutChartCard(
                    title: '1. จำแนกตามประเภทบุคลากร',
                    icon: Icons.badge_outlined,
                    accentColor: Colors.blue.shade800,
                    dataMap: facultyTypeMap,
                    colorPalette: const [Color(0xFF2563EB), Color(0xFF0D9488), Color(0xFFD97706)],
                    unit: 'ท่าน',
                  );

                  final facultyChart2 = _buildDonutChartCard(
                    title: '2. จำแนกตามสายงานวิชาการ',
                    icon: Icons.school_outlined,
                    accentColor: const Color(0xFF1B5E20),
                    dataMap: facultyTrackMap,
                    colorPalette: const [Color(0xFF059669), Color(0xFF0284C7)],
                    unit: 'ท่าน',
                  );

                  final facultyChart3 = _buildDonutChartCard(
                    title: '3. จำแนกตามตำแหน่งงาน',
                    icon: Icons.work_outline_rounded,
                    accentColor: Colors.teal.shade800,
                    dataMap: facultyPosMap,
                    colorPalette: Colors.primaries,
                    unit: 'ท่าน',
                  );

                  final facultyChart4 = _buildDonutChartCard(
                    title: '4. จำแนกตามแหล่งงบประมาณ (แผ่นดิน / รายได้)',
                    icon: Icons.account_balance_wallet_outlined,
                    accentColor: Colors.indigo.shade800,
                    dataMap: facultyBudgetMap,
                    colorPalette: const [Color(0xFF1D4ED8), Color(0xFFD97706)],
                    unit: 'ท่าน',
                  );

                  final facultyChart5 = _buildDonutChartCard(
                    title: '5. จำแนกตามสาขาวิชา / หน่วยงาน',
                    icon: Icons.domain_outlined,
                    accentColor: Colors.deepPurple.shade800,
                    dataMap: facultyDeptMap,
                    colorPalette: const [
                      Color(0xFF1B5E20), Color(0xFF1D4ED8), Color(0xFF0D9488), Color(0xFFD97706),
                      Color(0xFF7C3AED), Color(0xFFDB2777), Color(0xFF0284C7), Color(0xFFEA580C),
                      Color(0xFF4F46E5), Color(0xFF475569),
                    ],
                    unit: 'ท่าน',
                  );

                  if (isNarrow) {
                    return Column(
                      children: [
                        facultyChart1,
                        const SizedBox(height: 12),
                        facultyChart2,
                        const SizedBox(height: 12),
                        facultyChart4,
                        const SizedBox(height: 12),
                        facultyChart3,
                        const SizedBox(height: 12),
                        facultyChart5,
                      ],
                    );
                  }
                  return Column(
                    children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: facultyChart1), const SizedBox(width: 14), Expanded(child: facultyChart2)]),
                      const SizedBox(height: 14),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: facultyChart4), const SizedBox(width: 14), Expanded(child: facultyChart3)]),
                      const SizedBox(height: 14),
                      facultyChart5,
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInlineStat(String title, String val, IconData icon, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600)),
            Text(val, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ],
    );
  }
}

class ProfileViewTab extends StatefulWidget {
  final Map<String, dynamic> profile;
  final ValueChanged<String> onRoleChanged;

  const ProfileViewTab({super.key, required this.profile, required this.onRoleChanged});

  @override
  State<ProfileViewTab> createState() => _ProfileViewTabState();
}

class _ProfileViewTabState extends State<ProfileViewTab> {
  bool isUploadingContract = false;

  @override
  void initState() {
    super.initState();
    _checkAndRecoverFiles();
  }

  List<Map<String, dynamic>> _getContractList() {
    final rawContracts = widget.profile['contracts'];
    if (rawContracts is List) {
      return List<Map<String, dynamic>>.from(
        rawContracts.whereType<Map>().map((e) => Map<String, dynamic>.from(e)),
      );
    }
    final legacyUrl = (widget.profile['contractFileUrl'] ?? widget.profile['contract_file_url'] ?? '').toString().trim();
    final legacyName = (widget.profile['contractFileName'] ?? widget.profile['contract_file_name'] ?? 'สัญญาจ้าง').toString().trim();
    if (legacyUrl.isNotEmpty) {
      return [
        {
          'name': legacyName,
          'url': legacyUrl,
          'uploaded_at': DateTime.now().toIso8601String(),
        }
      ];
    }
    return [];
  }

  List<String> _getRolesList() {
    final rawRoles = widget.profile['roles'];
    if (rawRoles is List) {
      final list = rawRoles.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      if (list.isNotEmpty) return sortRolesByPriority(list);
    }
    final singleRole = (widget.profile['role'] ?? 'อาจารย์').toString().trim();
    return singleRole.isNotEmpty ? [singleRole] : ['อาจารย์'];
  }

  List<String> _getPositionsList() {
    final rawPositions = widget.profile['positions'];
    if (rawPositions is List) {
      final list = rawPositions.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      if (list.isNotEmpty) return list;
    }
    final singlePos = (widget.profile['position'] ?? 'อาจารย์').toString().trim();
    if (singlePos.contains(',')) {
      return singlePos.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    }
    return singlePos.isNotEmpty ? [singlePos] : ['อาจารย์'];
  }

  Future<void> _checkAndRecoverFiles() async {
    final empId = widget.profile['employeeId'] ?? 'USER001';
    bool needUpdate = false;

    try {
      if ((widget.profile['profileImage1Url'] ?? '').toString().isEmpty) {
        final files = await supabase.storage.from('avatars').list();
        final matches = files.where((f) => f.name.contains('${empId}_white')).toList();
        if (matches.isNotEmpty) {
          matches.sort((a, b) => (b.createdAt ?? '').compareTo(a.createdAt ?? ''));
          widget.profile['profileImage1Url'] = supabase.storage.from('avatars').getPublicUrl(matches.first.name);
          needUpdate = true;
        }
      }
      if ((widget.profile['profileImage2Url'] ?? '').toString().isEmpty) {
        final files = await supabase.storage.from('avatars').list();
        final matches = files.where((f) => f.name.contains('${empId}_suit')).toList();
        if (matches.isNotEmpty) {
          matches.sort((a, b) => (b.createdAt ?? '').compareTo(a.createdAt ?? ''));
          widget.profile['profileImage2Url'] = supabase.storage.from('avatars').getPublicUrl(matches.first.name);
          needUpdate = true;
        }
      }
      if (needUpdate && mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('Error recovering storage files: $e');
    }
  }

  Future<void> _uploadNewContract() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
      if (result != null && result.files.single.bytes != null) {
        setState(() => isUploadingContract = true);
        final file = result.files.single;
        final bytes = file.bytes!;
        final fileName = file.name;
        final ext = file.extension ?? 'pdf';
        final empId = widget.profile['employeeId'] ?? 'user';
        final storagePath = 'contract_${empId}_${DateTime.now().millisecondsSinceEpoch}.$ext';

        final uploadedUrl = await SupabaseDataService.uploadStorageFile(
          bucket: 'contracts',
          path: storagePath,
          bytes: bytes,
        );

        if (uploadedUrl != null) {
          final currentList = _getContractList();
          currentList.insert(0, {
            'name': fileName,
            'url': uploadedUrl,
            'uploaded_at': DateTime.now().toIso8601String(),
          });

          await supabase.from('profiles').update({
            'contracts': currentList,
            'contract_file_url': uploadedUrl,
            'contract_file_name': fileName,
          }).eq('id', empId);

          widget.profile['contracts'] = currentList;
          widget.profile['contractFileUrl'] = uploadedUrl;
          widget.profile['contractFileName'] = fileName;
          appUserData['contracts'] = currentList;
          appUserData['contractFileUrl'] = uploadedUrl;
          appUserData['contractFileName'] = fileName;

          if (mounted) {
            showAppSnackBar(context, message: 'อัปโหลดสัญญาจ้าง "$fileName" สำเร็จ');
            setState(() {});
          }
        }
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการอัปโหลด: $e', isError: true);
    } finally {
      if (mounted) setState(() => isUploadingContract = false);
    }
  }

  Future<void> _deleteContract(int index) async {
    final list = _getContractList();
    if (index < 0 || index >= list.length) return;

    final target = list[index];
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันลบสัญญาจ้าง'),
        content: Text('คุณต้องการลบ "${target['name']}" หรือไม่?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ยืนยันลบ'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      list.removeAt(index);
      final empId = widget.profile['employeeId'] ?? 'user';
      final latestUrl = list.isNotEmpty ? list.first['url'] : '';
      final latestName = list.isNotEmpty ? list.first['name'] : '';

      await supabase.from('profiles').update({
        'contracts': list,
        'contract_file_url': latestUrl,
        'contract_file_name': latestName,
      }).eq('id', empId);

      widget.profile['contracts'] = list;
      widget.profile['contractFileUrl'] = latestUrl;
      widget.profile['contractFileName'] = latestName;
      appUserData['contracts'] = list;
      appUserData['contractFileUrl'] = latestUrl;
      appUserData['contractFileName'] = latestName;

      setState(() {});
      if (mounted) showAppSnackBar(context, message: 'ลบสัญญาจ้างเรียบร้อย');
    } catch (e) {
      if (mounted) showAppSnackBar(context, message: 'เกิดข้อผิดพลาด: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final fullName = '${profile['title'] ?? ''} ${profile['firstName'] ?? ''} ${profile['lastName'] ?? ''}'.trim();
    final fullNameEn = '${profile['titleEn'] ?? ''} ${profile['firstNameEn'] ?? ''} ${profile['lastNameEn'] ?? ''}'.trim();
    final img1 = profile['profileImage1Bytes'];
    final img2 = profile['profileImage2Bytes'];
    final String img1Url = profile['profileImage1Url'] ?? '';
    final String img2Url = profile['profileImage2Url'] ?? '';

    final accum = appLeaveStats['vacation_accumulated'] ?? 0;
    final quota = appLeaveStats['vacation_quota'] ?? 10;
    final used = appLeaveStats['vacation_used'] ?? 0;
    final remaining = (accum + quota) - used;

    final roles = _getRolesList();
    final positions = _getPositionsList();
    final contracts = _getContractList();
    final department = (profile['department'] ?? 'สาขาวิชาวิทยาการคอมพิวเตอร์').toString();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isSmall = constraints.maxWidth < 640;
                    if (isSmall) {
                      return Column(
                        children: [
                          Row(
                            children: [
                              Expanded(child: _buildUserStatBox('สถานะปฏิบัติงาน', 'ปกติ (ประจำการ)', Icons.check_circle_outline, const Color(0xFF1B5E20))),
                              const SizedBox(width: 8),
                              Expanded(child: _buildUserStatBox('ลาพักผ่อนคงเหลือ', '$remaining วัน', Icons.beach_access_outlined, Colors.teal)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(child: _buildUserStatBox('ลาป่วยสะสม', '${appLeaveStats['sick_days'] ?? 0} วัน', Icons.sick_outlined, Colors.orange)),
                              const SizedBox(width: 8),
                              Expanded(child: _buildUserStatBox('ลากิจสะสม', '${appLeaveStats['personal_days'] ?? 0} วัน', Icons.assignment_outlined, Colors.blue)),
                            ],
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: _buildUserStatBox('สถานะปฏิบัติงาน', 'ปกติ (ประจำการ)', Icons.check_circle_outline, const Color(0xFF1B5E20))),
                        const SizedBox(width: 8),
                        Expanded(child: _buildUserStatBox('ลาพักผ่อนคงเหลือ', '$remaining วัน', Icons.beach_access_outlined, Colors.teal)),
                        const SizedBox(width: 8),
                        Expanded(child: _buildUserStatBox('ลาป่วยสะสม', '${appLeaveStats['sick_days'] ?? 0} วัน', Icons.sick_outlined, Colors.orange)),
                        const SizedBox(width: 8),
                        Expanded(child: _buildUserStatBox('ลากิจสะสม', '${appLeaveStats['personal_days'] ?? 0} วัน', Icons.assignment_outlined, Colors.blue)),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),

              Card(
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
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 560;
                          final avatarRow = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Tooltip(
                                message: 'รูปชุดขาว',
                                child: CircleAvatar(
                                  radius: 38,
                                  backgroundColor: Colors.grey.shade100,
                                  backgroundImage: img1 != null
                                      ? MemoryImage(img1)
                                      : (img1Url.isNotEmpty ? NetworkImage(img1Url) as ImageProvider : null),
                                  child: img1 == null && img1Url.isEmpty
                                      ? const Icon(Icons.person, size: 34, color: Colors.blueGrey)
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Tooltip(
                                message: 'รูปชุดสูท',
                                child: CircleAvatar(
                                  radius: 38,
                                  backgroundColor: Colors.grey.shade100,
                                  backgroundImage: img2 != null
                                      ? MemoryImage(img2)
                                      : (img2Url.isNotEmpty ? NetworkImage(img2Url) as ImageProvider : null),
                                  child: img2 == null && img2Url.isEmpty
                                      ? const Icon(Icons.person_outline, size: 34, color: Colors.blueGrey)
                                      : null,
                                ),
                              ),
                            ],
                          );

                          final nameColumn = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    fullName.isEmpty ? 'ยังไม่ระบุชื่อ' : fullName,
                                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                  ),
                                  for (final r in roles)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1B5E20).withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFF1B5E20).withValues(alpha: 0.3)),
                                      ),
                                      child: Text(
                                        r,
                                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20)),
                                      ),
                                    ),
                                ],
                              ),
                              if (fullNameEn.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(fullNameEn, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                              ],
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.school, size: 14, color: Color(0xFF1B5E20)),
                                  const SizedBox(width: 4),
                                  Text(
                                    department,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20)),
                                  ),
                                ],
                              ),
                            ],
                          );

                          final actionBtns = ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1B5E20),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('แก้ไขข้อมูล / อัปโหลด', style: TextStyle(fontSize: 13)),
                            onPressed: () {
                              Navigator.push(
                                context,
                                createModernRoute(const EditProfilePage()),
                              ).then((_) {
                                _checkAndRecoverFiles();
                                if (mounted) setState(() {});
                              });
                            },
                          );

                          if (isNarrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    avatarRow,
                                    const SizedBox(width: 14),
                                    Expanded(child: nameColumn),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                actionBtns,
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              avatarRow,
                              const SizedBox(width: 18),
                              Expanded(child: nameColumn),
                              actionBtns,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 18),
                      const Divider(height: 1),
                      const SizedBox(height: 16),

                      const Text('ข้อมูลประวัติบุคลากร', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                      const SizedBox(height: 12),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 620;
                          final col1 = Column(
                            children: [
                              _buildDetailItem(Icons.badge_outlined, 'รหัสพนักงาน', profile['employeeId']),
                              _buildDetailItem(
                                Icons.credit_card_outlined,
                                profile['nationality'] == 'ไทย' ? 'เลขบัตรประชาชน' : 'เลขหนังสือเดินทาง',
                                profile['idCardOrPassport'],
                              ),
                              _buildDetailItem(Icons.cake_outlined, 'วันเกิด / อายุ', '${profile['birthDate']} (${profile['age']} ปี)'),
                              _buildDetailItem(Icons.public_outlined, 'สัญชาติ', profile['nationality']),
                            ],
                          );

                          final col2 = Column(
                            children: [
                              _buildDetailItem(Icons.phone_outlined, 'เบอร์โทรศัพท์', profile['phone']),
                              _buildDetailItem(Icons.email_outlined, 'อีเมลส่วนตัว', profile['email']),
                              _buildDetailItem(Icons.home_outlined, 'ที่อยู่ตามทะเบียนบ้าน', profile['registeredAddress'] ?? profile['address'] ?? ''),
                              _buildDetailItem(Icons.markunread_mailbox_outlined, 'ที่อยู่ที่ติดต่อได้', profile['contactAddress'] ?? profile['address'] ?? ''),
                            ],
                          );

                          if (isNarrow) {
                            return Column(children: [col1, col2]);
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: col1),
                              const SizedBox(width: 20),
                              Expanded(child: col2),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      const Divider(height: 1),
                      const SizedBox(height: 16),

                      const Text('ข้อมูลการบรรจุ อายุงาน', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                      const SizedBox(height: 12),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 620;
                          final rawWorkStart = profile['workStartDate'] ?? profile['work_start_date'] ?? '';
                          final int wYears = int.tryParse((profile['workYears'] ?? profile['work_years'] ?? 0).toString()) ?? 0;
                          final int wMonths = int.tryParse((profile['workMonths'] ?? profile['work_months'] ?? 0).toString()) ?? 0;
                          final parsedWorkDt = parseWorkDate(rawWorkStart);
                          final String workStartDisplay = parsedWorkDt != null
                              ? '${parsedWorkDt.day} ${thaiMonths[parsedWorkDt.month]} ${parsedWorkDt.year + 543}'
                              : '-';
                          final String workDurationDisplay = formatWorkDurationText(
                            workStartDate: rawWorkStart,
                            workYears: wYears,
                            workMonths: wMonths,
                          );
                          final col1 = Column(
                            children: [
                              _buildDetailItem(Icons.work_outline, 'ตำแหน่งทั้งหมด', positions.join(', ')),
                              _buildDetailItem(Icons.category_outlined, 'ประเภทบุคลากร', profile['type']),
                              _buildDetailItem(Icons.event_available_outlined, 'วันที่เริ่มปฏิบัติงาน', workStartDisplay),
                            ],
                          );

                          final col2 = Column(
                            children: [
                              _buildDetailItem(Icons.school_outlined, 'สาขาวิชา', department),
                              _buildDetailItem(Icons.account_balance_outlined, 'สังกัด', profile['faculty']),
                              _buildDetailItem(Icons.hourglass_bottom_rounded, 'อายุงานราชการ', workDurationDisplay),
                            ],
                          );

                          if (isNarrow) {
                            return Column(children: [col1, col2]);
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: col1),
                              const SizedBox(width: 20),
                              Expanded(child: col2),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      const Divider(height: 1),
                      const SizedBox(height: 16),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.folder_shared_outlined, color: Color(0xFF15803D), size: 20),
                              SizedBox(width: 8),
                              Text('เอกสารสัญญาจ้างและคำสั่งแต่งตั้ง', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                            ],
                          ),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.teal.shade800,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: isUploadingContract
                                ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Icon(Icons.add, size: 15),
                            label: Text(isUploadingContract ? 'กำลังอัปโหลด...' : '+ อัปโหลดสัญญาเพิ่ม', style: const TextStyle(fontSize: 11.5)),
                            onPressed: isUploadingContract ? null : _uploadNewContract,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      if (contracts.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade200)),
                          child: const Text('ยังไม่มีเอกสารสัญญาจ้างในระบบ กดปุ่มด้านบนเพื่อเพิ่มเอกสาร', style: TextStyle(color: Colors.grey, fontSize: 12)),
                        )
                      else
                        Column(
                          children: List.generate(contracts.length, (idx) {
                            final c = contracts[idx];
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.teal.shade50.withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.teal.shade200),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.description_outlined, color: Colors.teal, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '${c['name'] ?? 'สัญญาจ้าง'}',
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.open_in_new, color: Colors.teal, size: 18),
                                    tooltip: 'เปิดดูเอกสาร',
                                    onPressed: () async {
                                      if ((c['url'] ?? '').toString().isNotEmpty) {
                                        await launchUrl(Uri.parse(c['url']));
                                      }
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18),
                                    tooltip: 'ลบสัญญาฉบับนี้',
                                    onPressed: () => _deleteContract(idx),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserStatBox(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: color.withValues(alpha: 0.12),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color), overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailItem(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: Colors.grey.shade500),
          const SizedBox(width: 8),
          SizedBox(
            width: 145,
            child: Text(label, style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
          ),
          Expanded(
            child: Text(
              value.trim().isEmpty ? '-' : value,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
            ),
          ),
        ],
      ),
    );
  }
}

class PortfolioManagementPage extends StatefulWidget {
  final Map<String, dynamic> profile;

  const PortfolioManagementPage({super.key, required this.profile});

  @override
  State<PortfolioManagementPage> createState() => _PortfolioManagementPageState();
}

class _PortfolioManagementPageState extends State<PortfolioManagementPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  List<String> categories = [
    '1. ประวัติการศึกษา',
    '2. ประวัติการทำงาน',
    '3. ประวัติการปฏิบัติราชการในมหาวิทยาลัยราชภัฏชัยภูมิ',
    '4. งานวิจัย',
    '5. ผลงานด้านการดำเนินงานโครงการ',
    '6. การฝึกอบรม',
    '7. ผลงานดีเด่น',
    '8. เครื่องราชอิสริยาภรณ์',
    '9. ผลงานด้านอื่น ๆ',
  ];

  late String selectedCategory;

  Map<String, List<String>> customHeadersMap = {};
  Map<String, List<Map<String, String>>> portfolioDataMap = {};

  bool isSaving = false;
  bool isNewestFirst = false;

  @override
  void initState() {
    super.initState();
    selectedCategory = categories.first;
    _initDefaultStructure();
    _loadPortfolioData();
  }

  void _initDefaultStructure() {
    customHeadersMap = {
      '1. ประวัติการศึกษา': ['ระดับการศึกษา', 'วุฒิ/สาขาวิชา', 'สถาบันการศึกษา', 'ปี พ.ศ. ที่สำเร็จ'],
      '2. ประวัติการทำงาน': ['ตำแหน่ง', 'หน่วยงาน/สถานที่ทำงาน', 'ช่วงเวลา (พ.ศ. - พ.ศ.)'],
      '3. ประวัติการปฏิบัติราชการในมหาวิทยาลัยราชภัฏชัยภูมิ': ['ตำแหน่ง/ภาระหน้าที่', 'สังกัด/คณะ/หน่วยงาน', 'คำสั่งแต่งตั้ง/ช่วงเวลา'],
      '4. งานวิจัย': ['ชื่อผลงานวิจัย', 'บทบาท (หัวหน้า/ผู้ร่วม)', 'แหล่งทุน/แหล่งตีพิมพ์เผยแพร่', 'ปี พ.ศ.'],
      '5. ผลงานด้านการดำเนินงานโครงการ': ['ชื่อโครงการ/กิจกรรม', 'บทบาทหน้าที่ในโครงการ', 'ปีงบประมาณ พ.ศ.'],
      '6. การฝึกอบรม': ['หลักสูตรการฝึกอบรม/สัมมนา', 'หน่วยงานผู้จัด', 'ช่วงเวลา/วันที่'],
      '7. ผลงานดีเด่น': ['ชื่อรางวัล/ผลงานดีเด่น', 'หน่วยงานที่มอบรางวัล', 'ปี พ.ศ. ที่ได้รับ'],
      '8. เครื่องราชอิสริยาภรณ์': ['ชั้นตราเครื่องราชอิสริยาภรณ์', 'วันที่ได้รับ / ปี พ.ศ.', 'ราชกิจจานุเบกษา เล่ม/ตอน/หน้า'],
      '9. ผลงานด้านอื่น ๆ': ['รายการผลงาน/ภาระงานอื่นๆ', 'รายละเอียด', 'วันที่/ปี พ.ศ.'],
    };

    for (final c in categories) {
      portfolioDataMap[c] = [];
    }
  }

  void _loadPortfolioData() {
    final rawPortfolio = widget.profile['portfolio_data'] ?? appUserData['portfolio_data'];
    if (rawPortfolio is Map) {
      if (rawPortfolio['__categories__'] is List) {
        final savedCats = (rawPortfolio['__categories__'] as List).map((e) => e.toString()).toList();
        for (final sc in savedCats) {
          if (!categories.contains(sc)) {
            categories.add(sc);
          }
        }
      }

      if (rawPortfolio['__headers__'] is Map) {
        final savedHeaders = rawPortfolio['__headers__'] as Map;
        savedHeaders.forEach((k, v) {
          if (v is List) {
            customHeadersMap[k.toString()] = v.map((e) => e.toString()).toList();
          }
        });
      }

      for (final c in categories) {
        if (rawPortfolio[c] is List) {
          portfolioDataMap[c] = (rawPortfolio[c] as List)
              .map((e) => Map<String, String>.from(e as Map))
              .toList();
        }
      }
    }
  }

  Future<void> _savePortfolioData() async {
    setState(() => isSaving = true);
    try {
      final empId = widget.profile['employeeId'] ?? widget.profile['id'];

      final Map<String, dynamic> payload = {
        '__categories__': categories,
        '__headers__': customHeadersMap,
      };
      portfolioDataMap.forEach((k, v) {
        payload[k] = v;
      });

      await supabase.from('profiles').update({
        'portfolio_data': payload,
      }).eq('id', empId);

      widget.profile['portfolio_data'] = payload;
      appUserData['portfolio_data'] = payload;

      if (mounted) {
        showAppSnackBar(context, message: 'บันทึกข้อมูลเรียบร้อยแล้ว');
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการบันทึก: $e', isError: true);
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  List<String> _getCurrentHeaders() {
    return customHeadersMap[selectedCategory] ?? ['หัวข้อที่ 1', 'หัวข้อที่ 2', 'หัวข้อที่ 3'];
  }

  void _openAddNewCategoryDialog() {
    final catNameCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.playlist_add_rounded, color: Color(0xFF1B5E20)),
            SizedBox(width: 8),
            Text('เพิ่มหมวดหมู่ใหม่', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ระบุชื่อหมวดหมู่ที่ต้องการเพิ่มใน CV:', style: TextStyle(fontSize: 12.5, color: Colors.blueGrey)),
              const SizedBox(height: 12),
              TextField(
                controller: catNameCtrl,
                decoration: InputDecoration(
                  labelText: 'ชื่อหมวดหมู่ใหม่',
                  hintText: 'เช่น ${categories.length + 1}. ผลงานแต่งตำรา/หนังสือ',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white),
            onPressed: () {
              final newCat = catNameCtrl.text.trim();
              if (newCat.isNotEmpty) {
                setState(() {
                  if (!categories.contains(newCat)) {
                    categories.add(newCat);
                    customHeadersMap[newCat] = ['รายการ/ชื่อเรื่อง', 'รายละเอียด', 'ปี พ.ศ.'];
                    portfolioDataMap[newCat] = [];
                  }
                  selectedCategory = newCat;
                });
                Navigator.pop(ctx);
                _savePortfolioData();
                showAppSnackBar(context, message: 'เพิ่มหมวดหมู่ "$newCat" เรียบร้อยแล้ว');
              }
            },
            child: const Text('บันทึกหมวดหมู่'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteCategory() async {
    if (categories.length <= 1) {
      showAppSnackBar(context, message: 'ไม่สามารถลบได้: ต้องมีหมวดหมู่อย่างน้อย 1 หมวดหมู่ในระบบ', isWarning: true);
      return;
    }

    final targetCat = selectedCategory;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.delete_forever_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('ยืนยันการลบหมวดหมู่', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text('คุณต้องการลบหมวดหมู่ "$targetCat" และข้อมูลทั้งหมดในหมวดหมู่นี้ใช่หรือไม่?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ยืนยันลบหมวดหมู่'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() {
        categories.remove(targetCat);
        customHeadersMap.remove(targetCat);
        portfolioDataMap.remove(targetCat);
        selectedCategory = categories.first;
      });
      await _savePortfolioData();
      if (mounted) {
        showAppSnackBar(context, message: 'ลบหมวดหมู่ "$targetCat" เรียบร้อยแล้ว');
      }
    }
  }



  void _openManageColumnsDialog() {
    final currentHeaders = List<String>.from(_getCurrentHeaders());
    final controllers = currentHeaders.map((h) => TextEditingController(text: h)).toList();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.view_column_rounded, color: Color(0xFF1B5E20)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ตั้งค่าคอลัมน์: $selectedCategory',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'กำหนดชื่อหัวข้อคอลัมน์ (ช่อง) ของตารางนี้ตามต้องการ:',
                      style: TextStyle(fontSize: 12.5, color: Colors.blueGrey),
                    ),
                    const SizedBox(height: 12),
                    for (int i = 0; i < controllers.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 12,
                              backgroundColor: const Color(0xFFE8F5E9),
                              child: Text('${i + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20))),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextFormField(
                                controller: controllers[i],
                                decoration: InputDecoration(
                                  labelText: 'ชื่อคอลัมน์ที่ ${i + 1}',
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            if (controllers.length > 1) ...[
                              const SizedBox(width: 4),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                tooltip: 'ลบคอลัมน์นี้',
                                onPressed: () {
                                  setDialogState(() {
                                    controllers.removeAt(i);
                                  });
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF1B5E20),
                        side: const BorderSide(color: Color(0xFF1B5E20)),
                      ),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('เพิ่มคอลัมน์ (ช่อง)', style: TextStyle(fontSize: 12.5)),
                      onPressed: () {
                        setDialogState(() {
                          controllers.add(TextEditingController(text: 'ช่องที่ ${controllers.length + 1}'));
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1B5E20),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  final newHeaders = controllers.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
                  if (newHeaders.isNotEmpty) {
                    setState(() {
                      customHeadersMap[selectedCategory] = newHeaders;
                    });
                    Navigator.pop(ctx);
                    _savePortfolioData();
                    showAppSnackBar(context, message: 'ปรับปรุงโครงสร้างคอลัมน์สำเร็จ');
                  }
                },
                child: const Text('บันทึกข้อมูล'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openAddRowDialog() {
    final headers = _getCurrentHeaders();
    final controllers = headers.map((h) => TextEditingController()).toList();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.add_circle_outline, color: Color(0xFF1B5E20)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'เพิ่มข้อมูล: $selectedCategory',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(headers.length, (idx) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Builder(
                    builder: (context) {
                      final h = headers[idx];
                      final isStrictYear = (h == 'ปี พ.ศ.' || h == 'ปี พ.ศ. ที่สำเร็จ' || h == 'ปีงบประมาณ พ.ศ.' || h == 'ปี พ.ศ. ที่ได้รับ');
                      return TextFormField(
                        controller: controllers[idx],
                        keyboardType: isStrictYear ? TextInputType.number : TextInputType.text,
                        inputFormatters: isStrictYear ? [FilteringTextInputFormatter.digitsOnly] : null,
                        decoration: InputDecoration(
                          labelText: h,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      );
                    },
                  ),
                );
              }),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E20),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final Map<String, String> row = {};
              for (int i = 0; i < headers.length; i++) {
                final txt = controllers[i].text.trim();
                row[headers[i]] = txt;
              }
              setState(() {
                portfolioDataMap[selectedCategory] ??= [];
                portfolioDataMap[selectedCategory]!.add(row);
              });
              Navigator.pop(ctx);
              _savePortfolioData();
            },
            child: const Text('บันทึกข้อมูล'),
          ),
        ],
      ),
    );
  }

  void _openEditRowDialog(int rowIndex) {
    final headers = _getCurrentHeaders();
    final currentMap = portfolioDataMap[selectedCategory]?[rowIndex] ?? {};
    final controllers = headers.map((h) => TextEditingController(text: currentMap[h] ?? '')).toList();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.edit_note_rounded, color: Color(0xFF1B5E20)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'แก้ไขข้อมูล: $selectedCategory (ลำดับที่ ${rowIndex + 1})',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(headers.length, (idx) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Builder(
                    builder: (context) {
                      final h = headers[idx];
                      final isStrictYear = (h == 'ปี พ.ศ.' || h == 'ปี พ.ศ. ที่สำเร็จ' || h == 'ปีงบประมาณ พ.ศ.' || h == 'ปี พ.ศ. ที่ได้รับ');
                      return TextFormField(
                        controller: controllers[idx],
                        keyboardType: isStrictYear ? TextInputType.number : TextInputType.text,
                        inputFormatters: isStrictYear ? [FilteringTextInputFormatter.digitsOnly] : null,
                        decoration: InputDecoration(
                          labelText: h,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      );
                    },
                  ),
                );
              }),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E20),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final Map<String, String> row = {};
              for (int i = 0; i < headers.length; i++) {
                final txt = controllers[i].text.trim();
                row[headers[i]] = txt;
              }
              setState(() {
                portfolioDataMap[selectedCategory]![rowIndex] = row;
              });
              Navigator.pop(ctx);
              _savePortfolioData();
              showAppSnackBar(context, message: 'อัปเดตข้อมูลสำเร็จ');
            },
            child: const Text('บันทึกข้อมูล'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportCategoryPdf() async {
    final pdf = pw.Document();
    final font = await PdfGoogleFonts.sarabunRegular();
    final fontBold = await PdfGoogleFonts.sarabunBold();

    final fullName = '${widget.profile['title'] ?? ''} ${widget.profile['firstName'] ?? ''} ${widget.profile['lastName'] ?? ''}'.trim();
    final faculty = widget.profile['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์';

    final headers = _getCurrentHeaders();
    final currentRows = portfolioDataMap[selectedCategory] ?? [];
    final tableData = currentRows.map((row) {
      return headers.map((h) {
        final val = (row[h] ?? '').trim();
        return val.isEmpty ? '-' : val;
      }).toList();
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 35),
        theme: pw.ThemeData.withFont(base: font, bold: fontBold),
        build: (context) => [
          pw.Center(
            child: pw.Text(
              selectedCategory,
              style: pw.TextStyle(font: fontBold, fontSize: 18),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Center(
            child: pw.Text(
              'บุคลากร: $fullName   สังกัด: $faculty',
              style: const pw.TextStyle(fontSize: 12),
            ),
          ),
          pw.Divider(thickness: 1, color: PdfColors.black),
          pw.SizedBox(height: 12),
          if (tableData.isEmpty)
            pw.Center(child: pw.Text('(-ยังไม่มีข้อมูลในหมวดนี้-)', style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey600)))
          else
            pw.TableHelper.fromTextArray(
              headers: headers,
              data: tableData,
              headerStyle: pw.TextStyle(font: fontBold, fontSize: 11),
              cellStyle: const pw.TextStyle(fontSize: 10),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
              cellAlignment: pw.Alignment.centerLeft,
              headerAlignment: pw.Alignment.center,
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            ),
        ],
      ),
    );

    await Printing.sharePdf(bytes: await pdf.save(), filename: '$selectedCategory-$fullName.pdf');
  }

  Future<void> _exportAllCategoriesPdf() async {
    final pdf = pw.Document();
    final font = await PdfGoogleFonts.sarabunRegular();
    final fontBold = await PdfGoogleFonts.sarabunBold();

    final fullName = '${widget.profile['title'] ?? ''} ${widget.profile['firstName'] ?? ''} ${widget.profile['lastName'] ?? ''}'.trim();
    final faculty = widget.profile['faculty'] ?? 'คณะศิลปศาสตร์และวิทยาศาสตร์';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 35),
        theme: pw.ThemeData.withFont(base: font, bold: fontBold),
        build: (context) {
          final List<pw.Widget> content = [];

          content.add(
            pw.Center(
              child: pw.Text(
                'ประวัติและผลงานวิชาการ (Curriculum Vitae)',
                style: pw.TextStyle(font: fontBold, fontSize: 20),
              ),
            ),
          );
          content.add(pw.SizedBox(height: 4));
          content.add(
            pw.Center(
              child: pw.Text(
                'บุคลากร: $fullName   สังกัด: $faculty',
                style: const pw.TextStyle(fontSize: 12.5),
              ),
            ),
          );
          content.add(pw.Divider(thickness: 1.2, color: PdfColors.black));
          content.add(pw.SizedBox(height: 10));

          for (final cat in categories) {
            final catHeaders = customHeadersMap[cat] ?? ['หัวข้อที่ 1', 'หัวข้อที่ 2', 'หัวข้อที่ 3'];
            final catRows = portfolioDataMap[cat] ?? [];
            final tableData = catRows.map((row) {
              return catHeaders.map((h) {
                final val = (row[h] ?? '').trim();
                return val.isEmpty ? '-' : val;
              }).toList();
            }).toList();

            content.add(
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 10, bottom: 4),
                child: pw.Text(
                  cat,
                  style: pw.TextStyle(font: fontBold, fontSize: 13, color: PdfColors.teal900),
                ),
              ),
            );

            if (tableData.isEmpty) {
              content.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 4),
                  child: pw.Text('(-ไม่มีข้อมูล-)', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
                ),
              );
            } else {
              content.add(
                pw.TableHelper.fromTextArray(
                  headers: catHeaders,
                  data: tableData,
                  headerStyle: pw.TextStyle(font: fontBold, fontSize: 9.5),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  cellAlignment: pw.Alignment.centerLeft,
                  headerAlignment: pw.Alignment.center,
                  cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                ),
              );
            }
            content.add(pw.SizedBox(height: 8));
          }

          return content;
        },
      ),
    );

    await Printing.sharePdf(bytes: await pdf.save(), filename: 'CV_ทั้งหมด-$fullName.pdf');
  }

  @override
  Widget build(BuildContext context) {
    final bool isAdmin = (appUserData['role'] ?? '').toString() == 'admin';
    final userFullName = '${appUserData['title'] ?? ''} ${appUserData['firstName'] ?? ''} ${appUserData['lastName'] ?? ''}'.trim();
    final userRole = (appUserData['role'] ?? 'อาจารย์').toString();

    final headers = _getCurrentHeaders();
    final rows = portfolioDataMap[selectedCategory] ?? [];

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1B5E20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                    tooltip: 'กลับ',
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'ประวัติและผลงานวิชาการ (CV)',
                          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 0.2),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'คณะศิลปศาสตร์และวิทยาศาสตร์ • มหาวิทยาลัยราชภัฏชัยภูมิ',
                          style: TextStyle(fontSize: 11, color: Colors.white70),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 28),
                    tooltip: 'เมนูระบบ',
                    onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      endDrawer: buildAppDrawer(context, userFullName, userRole, isAdmin, ({required icon, required title, required index, color}) {
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          child: ListTile(
            leading: Icon(icon, color: color ?? Colors.grey.shade700),
            title: Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
            onTap: () {
              Navigator.pop(context);
              Navigator.pushReplacement(context, createModernRoute(MainDashboard(initialIndex: index)));
            },
          ),
        );
      }),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: Colors.grey.shade200),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.category_rounded, color: Color(0xFF1B5E20), size: 20),
                                SizedBox(width: 8),
                                Text('เลือกหมวดหมู่ข้อมูลที่ต้องการจัดการ:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              ],
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1B5E20),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                                  label: const Text('ส่งออกข้อมูลทั้งหมด (PDF)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                  onPressed: _exportAllCategoriesPdf,
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF1B5E20),
                                    side: const BorderSide(color: Color(0xFF1B5E20)),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: const Icon(Icons.playlist_add, size: 16),
                                  label: const Text('+ เพิ่มหมวดหมู่ใหม่', style: TextStyle(fontSize: 12)),
                                  onPressed: _openAddNewCategoryDialog,
                                ),
                                if (categories.length > 1)
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red.shade700,
                                      side: BorderSide(color: Colors.red.shade300),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    icon: const Icon(Icons.delete_forever_outlined, size: 16),
                                    label: const Text('ลบหมวดหมู่นี้', style: TextStyle(fontSize: 12)),
                                    onPressed: _confirmDeleteCategory,
                                  ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          value: categories.contains(selectedCategory) ? selectedCategory : categories.first,
                          isExpanded: true,
                          decoration: InputDecoration(
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                          ),
                          items: categories.map((cat) {
                            return DropdownMenuItem(
                              value: cat,
                              child: Text(cat, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => selectedCategory = val);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                Card(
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
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isMobile = constraints.maxWidth < 620;
                            final titleWidget = Row(
                              children: [
                                const Icon(Icons.table_chart_outlined, color: Color(0xFF1B5E20), size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    selectedCategory,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            );

                            final actionBtns = Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.teal.shade800,
                                    side: BorderSide(color: Colors.teal.shade300),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: Icon(isNewestFirst ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded, size: 16),
                                  label: Text(
                                    isNewestFirst ? 'เรียงลำดับ: มากไปน้อย (4-3-2-1)' : 'เรียงลำดับ: น้อยไปมาก (1-2-3-4)',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                  onPressed: () {
                                    setState(() => isNewestFirst = !isNewestFirst);
                                  },
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF1B5E20),
                                    side: const BorderSide(color: Color(0xFF1B5E20)),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: const Icon(Icons.tune_rounded, size: 16),
                                  label: const Text('ตั้งค่าหัวข้อคอลัมน์ตาราง', style: TextStyle(fontSize: 12)),
                                  onPressed: _openManageColumnsDialog,
                                ),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.indigo,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: const Icon(Icons.download_rounded, size: 16),
                                  label: const Text('ดาวน์โหลด PDF', style: TextStyle(fontSize: 12)),
                                  onPressed: _exportCategoryPdf,
                                ),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1B5E20),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('+ เพิ่มข้อมูล', style: TextStyle(fontSize: 12)),
                                  onPressed: _openAddRowDialog,
                                ),
                              ],
                            );

                            if (isMobile) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  titleWidget,
                                  const SizedBox(height: 10),
                                  actionBtns,
                                ],
                              );
                            }
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(child: titleWidget),
                                actionBtns,
                              ],
                            );
                          },
                        ),
                        const Divider(height: 24),

                        if (rows.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(36),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Column(
                              children: [
                                Icon(Icons.post_add_rounded, size: 40, color: Colors.grey.shade400),
                                const SizedBox(height: 8),
                                Text(
                                  'ยังไม่มีข้อมูลใน "$selectedCategory"',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Colors.grey),
                                ),
                                const SizedBox(height: 4),
                                const Text('สามารถกด "ตั้งค่าหัวข้อคอลัมน์ตาราง" เพื่อแบ่งช่อง หรือกด "+ เพิ่มข้อมูล" เพื่อเริ่มกรอก', style: TextStyle(fontSize: 12, color: Colors.grey)),
                              ],
                            ),
                          )
                        else
                          LayoutBuilder(
                            builder: (context, tableConstraints) {
                              final displayIndices = List<int>.generate(rows.length, (i) => isNewestFirst ? (rows.length - 1 - i) : i);
                              final Map<int, TableColumnWidth> colWidths = {
                                0: const FixedColumnWidth(64),
                                for (int c = 0; c < headers.length; c++) c + 1: const FlexColumnWidth(1),
                                headers.length + 1: const FixedColumnWidth(84),
                              };

                              final double minTableWidth = math.max(tableConstraints.maxWidth, headers.length * 150.0 + 150.0);
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: SizedBox(
                                  width: minTableWidth,
                                  child: Table(
                                    columnWidths: colWidths,
                                  border: TableBorder.all(color: Colors.grey.shade300),
                                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                                  children: [
                                    TableRow(
                                      decoration: BoxDecoration(color: Colors.grey.shade100),
                                      children: [
                                        InkWell(
                                          onTap: () => setState(() => isNewestFirst = !isNewestFirst),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                                            child: Row(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                const Text('ลำดับ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                                                const SizedBox(width: 2),
                                                Icon(
                                                  isNewestFirst ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                                                  size: 14,
                                                  color: const Color(0xFF1B5E20),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        ...headers.map((h) => Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                          child: Text(h, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5), textAlign: TextAlign.center),
                                        )),
                                        const Padding(padding: EdgeInsets.symmetric(horizontal: 8, vertical: 10), child: Text('จัดการ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5), textAlign: TextAlign.center)),
                                      ],
                                    ),
                                    for (int displayIdx = 0; displayIdx < displayIndices.length; displayIdx++)
                                      TableRow(
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                            child: Text(
                                              '${displayIndices[displayIdx] + 1}',
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                          ...headers.map((h) {
                                            final val = (rows[displayIndices[displayIdx]][h] ?? '').trim();
                                            return Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                              child: Text(
                                                val.isEmpty ? '-' : val,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: val.isEmpty ? Colors.grey.shade500 : const Color(0xFF0F172A),
                                                ),
                                              ),
                                            );
                                          }),
                                          Center(
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                IconButton(
                                                  icon: const Icon(Icons.edit_outlined, color: Colors.blueAccent, size: 18),
                                                  tooltip: 'แก้ไขข้อมูลแถวนี้',
                                                  padding: EdgeInsets.zero,
                                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                  onPressed: () => _openEditRowDialog(displayIndices[displayIdx]),
                                                ),
                                                IconButton(
                                                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18),
                                                  tooltip: 'ลบแถวนี้',
                                                  padding: EdgeInsets.zero,
                                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                  onPressed: () {
                                                    final targetIdx = displayIndices[displayIdx];
                                                    setState(() {
                                                      rows.removeAt(targetIdx);
                                                    });
                                                    _savePortfolioData();
                                                  },
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                                ),
                              );
                            },
                          ),
                      ],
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

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();

  late String title;
  late String titleEn;
  late String nationality;

  late String type;
  late String contractBudgetSource;

  late String academicTrack;
  final String faculty = 'คณะศิลปศาสตร์และวิทยาศาสตร์';
  late String department;

  List<String> selectedPositions = ['อาจารย์'];

  late final TextEditingController firstNameCtrl;
  late final TextEditingController lastNameCtrl;
  late final TextEditingController firstNameEnCtrl;
  late final TextEditingController lastNameEnCtrl;
  late final TextEditingController employeeIdCtrl;
  late final TextEditingController idCardOrPassportCtrl;
  late final TextEditingController phoneCtrl;
  late final TextEditingController registeredAddressCtrl;
  late final TextEditingController contactAddressCtrl;
  late final TextEditingController emailCtrl;

  DateTime? selectedBirthDate;
  int? calculatedAge;
  DateTime? selectedWorkStartDate;
  int calculatedWorkYears = 0;
  int calculatedWorkMonths = 0;
  bool isSameAddress = false;

  Uint8List? img1Bytes;
  Uint8List? img2Bytes;

  String img1Url = '';
  String img2Url = '';

  bool isUploadingImg1 = false;
  bool isUploadingImg2 = false;
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    _initFormData();
  }

  void _initFormData() {
    final curTitle = appUserData['title'] ?? 'อาจารย์';
    title = kThaiTitles.contains(curTitle) ? curTitle : 'อาจารย์';
    titleEn = kTitleMapping[title] ?? 'Lect.';

    nationality = (appUserData['nationality'] == 'ต่างชาติ') ? 'ต่างชาติ' : 'ไทย';

    final rawPositions = appUserData['positions'];
    if (rawPositions is List) {
      selectedPositions = rawPositions.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    } else {
      final curPos = (appUserData['position'] ?? 'อาจารย์').toString().trim();
      if (curPos.contains(',')) {
        selectedPositions = curPos.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      } else if (curPos.isNotEmpty) {
        selectedPositions = [curPos];
      }
    }
    if (selectedPositions.isEmpty) selectedPositions = ['อาจารย์'];

    final rawType = (appUserData['type'] ?? 'ข้าราชการ').toString();
    contractBudgetSource = rawType.contains('รายได้') ? 'งบประมาณรายได้' : 'งบประมาณแผ่นดิน';
    if (rawType.contains('อัตราจ้าง')) {
      type = 'พนักงานอัตราจ้าง';
    } else if (rawType.contains('มหาวิทยาลัย') || rawType.contains('มหาลัย')) {
      type = 'พนักงานประจำมหาวิทยาลัย';
    } else {
      type = 'ข้าราชการ';
    }

    final rawTrack = (appUserData['academicTrack'] ?? appUserData['academic_track'] ?? '').toString();
    academicTrack = rawTrack.contains('สนับสนุน') ? 'สนับสนุน' : 'สอน';

    final rawDept = (appUserData['department'] ?? '').toString().trim();
    department = kFacultyDepartments.contains(rawDept) ? rawDept : kFacultyDepartments.first;

    firstNameCtrl = TextEditingController(text: appUserData['firstName']);
    lastNameCtrl = TextEditingController(text: appUserData['lastName']);
    firstNameEnCtrl = TextEditingController(text: appUserData['firstNameEn']);
    lastNameEnCtrl = TextEditingController(text: appUserData['lastNameEn']);
    employeeIdCtrl = TextEditingController(text: appUserData['employeeId']);
    idCardOrPassportCtrl = TextEditingController(text: appUserData['idCardOrPassport']);
    phoneCtrl = TextEditingController(text: appUserData['phone']);
    registeredAddressCtrl = TextEditingController(text: appUserData['registeredAddress'] ?? appUserData['address'] ?? '');
    contactAddressCtrl = TextEditingController(text: appUserData['contactAddress'] ?? appUserData['address'] ?? '');
    emailCtrl = TextEditingController(text: appUserData['email']);

    final bStr = appUserData['birthDate']?.toString() ?? '';
    if (bStr.isNotEmpty) {
      try {
        final parts = bStr.split('/');
        if (parts.length == 3) {
          final d = int.parse(parts[0]);
          final m = int.parse(parts[1]);
          int y = int.parse(parts[2]);
          if (y > 2400) y -= 543;
          selectedBirthDate = DateTime(y, m, d);
        }
      } catch (_) {}
    }
    calculatedAge = int.tryParse(appUserData['age']?.toString() ?? '');

    final wStr = (appUserData['workStartDate'] ?? appUserData['work_start_date'] ?? '').toString();
    selectedWorkStartDate = parseWorkDate(wStr);
    final dur = calculateWorkDuration(
      selectedWorkStartDate ?? wStr,
      fallbackYears: int.tryParse((appUserData['workYears'] ?? 0).toString()) ?? 0,
      fallbackMonths: int.tryParse((appUserData['workMonths'] ?? 0).toString()) ?? 0,
    );
    calculatedWorkYears = dur['years'] ?? 0;
    calculatedWorkMonths = dur['months'] ?? 0;

    if (registeredAddressCtrl.text.isNotEmpty && registeredAddressCtrl.text == contactAddressCtrl.text) {
      isSameAddress = true;
    }

    img1Bytes = appUserData['profileImage1Bytes'];
    img2Bytes = appUserData['profileImage2Bytes'];
    img1Url = appUserData['profileImage1Url'] ?? '';
    img2Url = appUserData['profileImage2Url'] ?? '';
  }

  void _pickBirthDate() async {
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('th', 'TH'),
      initialDate: selectedBirthDate ?? DateTime(1995, 1, 1),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        selectedBirthDate = picked;
        final today = DateTime.now();
        int age = today.year - picked.year;
        if (today.month < picked.month || (today.month == picked.month && today.day < picked.day)) {
          age--;
        }
        calculatedAge = age;
      });
    }
  }

  void _pickWorkStartDate() async {
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('th', 'TH'),
      initialDate: selectedWorkStartDate ?? DateTime(2020, 1, 1),
      firstDate: DateTime(1975),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        selectedWorkStartDate = picked;
        final dur = calculateWorkDuration(picked);
        calculatedWorkYears = dur['years'] ?? 0;
        calculatedWorkMonths = dur['months'] ?? 0;
      });
    }
  }

  Future<void> _pickAndUploadImage(bool isFirst) async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (result != null && result.files.single.bytes != null) {
      final bytes = result.files.single.bytes!;
      final ext = result.files.single.extension ?? 'jpg';
      final empId = appUserData['employeeId'];
      final safePath = isFirst
          ? '${empId}_white_${DateTime.now().millisecondsSinceEpoch}.$ext'
          : '${empId}_suit_${DateTime.now().millisecondsSinceEpoch}.$ext';

      setState(() {
        if (isFirst) {
          isUploadingImg1 = true;
        } else {
          isUploadingImg2 = true;
        }
      });

      final uploadedUrl = await SupabaseDataService.uploadStorageFile(
        bucket: 'avatars',
        path: safePath,
        bytes: bytes,
      );

      setState(() {
        if (isFirst) {
          isUploadingImg1 = false;
          img1Bytes = bytes;
          if (uploadedUrl != null) {
            img1Url = uploadedUrl;
            appUserData['profileImage1Url'] = uploadedUrl;
            appUserData['profileImage1Bytes'] = bytes;
          }
        } else {
          isUploadingImg2 = false;
          img2Bytes = bytes;
          if (uploadedUrl != null) {
            img2Url = uploadedUrl;
            appUserData['profileImage2Url'] = uploadedUrl;
            appUserData['profileImage2Bytes'] = bytes;
          }
        }
      });

      if (uploadedUrl != null) {
        try {
          await supabase.from('profiles').update({
            isFirst ? 'profile_image1_url' : 'profile_image2_url': uploadedUrl,
          }).eq('id', empId);
        } catch (_) {}
      }

      if (mounted) showAppSnackBar(context, message: 'อัปโหลดรูปภาพสำเร็จ');
    }
  }

  void _saveUpdatedProfile() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => isSaving = true);

    try {
      final empId = employeeIdCtrl.text.trim();
      final regAddr = registeredAddressCtrl.text.trim();
      final contactAddr = isSameAddress ? regAddr : contactAddressCtrl.text.trim();
      final birthStr = selectedBirthDate == null ? '' : '${selectedBirthDate!.day}/${selectedBirthDate!.month}/${selectedBirthDate!.year}';
      final ageStr = calculatedAge?.toString() ?? '';

      final bool isUniversityStaff = type == 'พนักงานประจำมหาวิทยาลัย';
      final bool isContractStaff = type == 'พนักงานอัตราจ้าง';
      final savedType = (isUniversityStaff || isContractStaff) ? '$type ($contractBudgetSource)' : type;

      final currentRole = (appUserData['role'] ?? 'อาจารย์').toString();
      final currentRoles = appUserData['roles'] ?? [currentRole];
      final positionStr = selectedPositions.join(', ');

      final String? workStartIso = selectedWorkStartDate == null
          ? null
          : '${selectedWorkStartDate!.year.toString().padLeft(4, '0')}-${selectedWorkStartDate!.month.toString().padLeft(2, '0')}-${selectedWorkStartDate!.day.toString().padLeft(2, '0')}';

      final entitlement = calculateVacationEntitlement(
        workStartDate: selectedWorkStartDate,
        workYears: calculatedWorkYears,
        workMonths: calculatedWorkMonths,
      );
      final int newQuota = entitlement['quota'] ?? 10;
      final int maxTotal = entitlement['maxTotal'] ?? 20;

      await supabase.from('profiles').upsert({
        'id': empId,
        'title': title,
        'title_en': titleEn,
        'first_name': firstNameCtrl.text.trim(),
        'last_name': lastNameCtrl.text.trim(),
        'first_name_en': firstNameEnCtrl.text.trim(),
        'last_name_en': lastNameEnCtrl.text.trim(),
        'nationality': nationality,
        'id_card_or_passport': idCardOrPassportCtrl.text.trim(),
        'birth_date': birthStr,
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
        'role': currentRole,
        'roles': currentRoles,
        'profile_image1_url': img1Url,
        'profile_image2_url': img2Url,
      });

      // อัปเดตโควตาวันลาพักผ่อนในตาราง leave_stats ให้สอดคล้องกับอายุงานทันที
      try {
        int curAccum = int.tryParse((appLeaveStats['vacation_accumulated'] ?? 0).toString()) ?? 0;
        if (curAccum + newQuota > maxTotal) {
          curAccum = (maxTotal - newQuota).clamp(0, maxTotal);
        }
        await supabase.from('leave_stats').upsert({
          'user_id': empId,
          'sick_count': appLeaveStats['sick_count'] ?? 0,
          'sick_days': appLeaveStats['sick_days'] ?? 0,
          'personal_count': appLeaveStats['personal_count'] ?? 0,
          'personal_days': appLeaveStats['personal_days'] ?? 0,
          'vacation_accumulated': curAccum,
          'vacation_quota': newQuota,
          'vacation_used': appLeaveStats['vacation_used'] ?? 0,
        });
        appLeaveStats['vacation_accumulated'] = curAccum;
        appLeaveStats['vacation_quota'] = newQuota;
        appLeaveStats['vacation_max_total'] = maxTotal;
      } catch (_) {}

      appUserData['title'] = title;
      appUserData['titleEn'] = titleEn;
      appUserData['firstName'] = firstNameCtrl.text.trim();
      appUserData['lastName'] = lastNameCtrl.text.trim();
      appUserData['firstNameEn'] = firstNameEnCtrl.text.trim();
      appUserData['lastNameEn'] = lastNameEnCtrl.text.trim();
      appUserData['nationality'] = nationality;
      appUserData['idCardOrPassport'] = idCardOrPassportCtrl.text.trim();
      appUserData['birthDate'] = birthStr;
      appUserData['age'] = ageStr;
      appUserData['workStartDate'] = workStartIso ?? '';
      appUserData['workYears'] = calculatedWorkYears;
      appUserData['workMonths'] = calculatedWorkMonths;
      appUserData['phone'] = phoneCtrl.text.trim();
      appUserData['email'] = emailCtrl.text.trim();
      appUserData['address'] = regAddr;
      appUserData['registeredAddress'] = regAddr;
      appUserData['contactAddress'] = contactAddr;
      appUserData['position'] = positionStr;
      appUserData['positions'] = selectedPositions;
      appUserData['department'] = department;
      appUserData['type'] = savedType;
      appUserData['academicTrack'] = academicTrack;
      appUserData['role'] = currentRole;
      appUserData['roles'] = currentRoles;
      appUserData['profileImage1Bytes'] = img1Bytes;
      appUserData['profileImage2Bytes'] = img2Bytes;
      appUserData['profileImage1Url'] = img1Url;
      appUserData['profileImage2Url'] = img2Url;

      if (!context.mounted) return;
      showAppSnackBar(context, message: 'บันทึกการแก้ไขข้อมูลสำเร็จ');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการบันทึก: $e', isError: true);
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: buildCustomFormAppBar(
        context: context,
        title: 'แก้ไขข้อมูลส่วนตัวและตำแหน่ง',
        subtitle: 'ระบบสารสนเทศบุคลากรระดับคณะ • มหาวิทยาลัยราชภัฏชัยภูมิ',
        icon: Icons.edit_note_rounded,
        gradientColors: const [Color(0xFF1B5E20), Color(0xFF2E7D32)],
        badgeText: 'แก้ไขโปรไฟล์',
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Form(
              key: _formKey,
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('1. รูปถ่ายประจำตัว (2 รูป)', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      const Text('เลือกไฟล์รูปภาพชุดขาวและชุดสูทเพื่อแสดงผลในระบบ', style: TextStyle(color: Colors.grey, fontSize: 12)),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    CircleAvatar(
                                      radius: 44,
                                      backgroundColor: Colors.grey.shade100,
                                      backgroundImage: img1Bytes != null
                                          ? MemoryImage(img1Bytes!)
                                          : (img1Url.isNotEmpty ? NetworkImage(img1Url) as ImageProvider : null),
                                      child: img1Bytes == null && img1Url.isEmpty ? const Icon(Icons.person, size: 40, color: Colors.grey) : null,
                                    ),
                                    if (isUploadingImg1)
                                      Container(
                                        width: 88,
                                        height: 88,
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.45),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Center(
                                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.grey.shade100, foregroundColor: Colors.black87, elevation: 0),
                                  icon: isUploadingImg1
                                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black87))
                                      : const Icon(Icons.upload_file, size: 14),
                                  label: Text(isUploadingImg1 ? 'กำลังอัปโหลด...' : 'รูปชุดขาว', style: const TextStyle(fontSize: 11.5)),
                                  onPressed: isUploadingImg1 ? null : () => _pickAndUploadImage(true),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    CircleAvatar(
                                      radius: 44,
                                      backgroundColor: Colors.grey.shade100,
                                      backgroundImage: img2Bytes != null
                                          ? MemoryImage(img2Bytes!)
                                          : (img2Url.isNotEmpty ? NetworkImage(img2Url) as ImageProvider : null),
                                      child: img2Bytes == null && img2Url.isEmpty ? const Icon(Icons.person_outline, size: 34, color: Colors.blueGrey) : null,
                                    ),
                                    if (isUploadingImg2)
                                      Container(
                                        width: 88,
                                        height: 88,
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.45),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Center(
                                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.grey.shade100, foregroundColor: Colors.black87, elevation: 0),
                                  icon: isUploadingImg2
                                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black87))
                                      : const Icon(Icons.upload_file, size: 15),
                                  label: Text(isUploadingImg2 ? 'กำลังอัปโหลด...' : 'รูปชุดสูท', style: const TextStyle(fontSize: 11.5)),
                                  onPressed: isUploadingImg2 ? null : () => _pickAndUploadImage(false),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 32),

                      const Text('2. ข้อมูลส่วนบุคคล', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 500;
                          final safeTitle = kThaiTitles.contains(title) ? title : kThaiTitles.first;
                          final titleField = DropdownButtonFormField<String>(
                            initialValue: safeTitle,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'คำนำหน้า (TH)', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                            items: kThaiTitles.map((th) => DropdownMenuItem(value: th, child: Text(th, overflow: TextOverflow.ellipsis))).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  title = val;
                                  titleEn = kTitleMapping[val] ?? '';
                                });
                              }
                            },
                          );

                          final fNameField = TextFormField(
                            controller: firstNameCtrl,
                            decoration: const InputDecoration(labelText: 'ชื่อ (ภาษาไทย) *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            validator: (val) => val == null || val.isEmpty ? 'กรุณากรอกชื่อ' : null,
                          );

                          final lNameField = TextFormField(
                            controller: lastNameCtrl,
                            decoration: const InputDecoration(labelText: 'นามสกุล (ภาษาไทย) *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            validator: (val) => val == null || val.isEmpty ? 'กรุณากรอกนามสกุล' : null,
                          );

                          if (isNarrow) {
                            return Column(
                              children: [
                                titleField,
                                const SizedBox(height: 10),
                                fNameField,
                                const SizedBox(height: 10),
                                lNameField,
                              ],
                            );
                          }
                          return Row(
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
                      const SizedBox(height: 10),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 500;
                          final titleEnField = TextFormField(
                            initialValue: titleEn,
                            key: ValueKey(titleEn),
                            readOnly: true,
                            decoration: const InputDecoration(labelText: 'Title (EN)', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF5F5F5), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                          );

                          final fNameEnField = TextFormField(
                            controller: firstNameEnCtrl,
                            decoration: const InputDecoration(labelText: 'First Name (EN)', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                          );

                          final lNameEnField = TextFormField(
                            controller: lastNameEnCtrl,
                            decoration: const InputDecoration(labelText: 'Last Name (EN)', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                          );

                          if (isNarrow) {
                            return Column(
                              children: [
                                titleEnField,
                                const SizedBox(height: 10),
                                fNameEnField,
                                const SizedBox(height: 10),
                                lNameEnField,
                              ],
                            );
                          }
                          return Row(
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
                        onPositionsChanged: (list) => setState(() => selectedPositions = list),
                      ),
                      const SizedBox(height: 10),

                      TextFormField(
                        controller: employeeIdCtrl,
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'รหัสพนักงาน (ล็อกโดยระบบ)', 
                          border: OutlineInputBorder(), 
                          filled: true, 
                          fillColor: Color(0xFFF1F5F9), 
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 10),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 480;
                          final safeNat = (nationality == 'ต่างชาติ') ? 'ต่างชาติ' : 'ไทย';
                          final natField = DropdownButtonFormField<String>(
                            initialValue: safeNat,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'สัญชาติ', 
                              border: OutlineInputBorder(), 
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                            ),
                            items: const ['ไทย', 'ต่างชาติ'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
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
                            validator: (val) {
                              if (val == null || val.isEmpty) return 'กรุณาระบุเลขเอกสาร';
                              if (nationality == 'ไทย' && val.length != 13) return 'กรุณากรอกเลขบัตรประชาชนให้ครบ 13 หลัก';
                              return null;
                            },
                          );

                          if (isNarrow) {
                            return Column(
                              children: [
                                natField,
                                const SizedBox(height: 10),
                                idField,
                              ],
                            );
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

                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              icon: const Icon(Icons.calendar_month, size: 16),
                              label: Text(
                                selectedBirthDate == null
                                    ? 'เลือกวันเกิด'
                                    : 'วันเกิด: ${selectedBirthDate!.day}/${selectedBirthDate!.month}/${selectedBirthDate!.year}',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              onPressed: _pickBirthDate,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: Container(
                              height: 48,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8), color: Colors.grey.shade50),
                              alignment: Alignment.centerLeft,
                              child: Text(
                                calculatedAge == null ? 'อายุ: - ปี' : 'อายุ: $calculatedAge ปี',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth < 460) {
                            return Column(
                              children: [
                                TextFormField(
                                  controller: phoneCtrl,
                                  maxLength: 10,
                                  keyboardType: TextInputType.phone,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: const InputDecoration(labelText: 'เบอร์โทรศัพท์ (10 หลัก)', border: OutlineInputBorder(), counterText: '', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                ),
                                const SizedBox(height: 10),
                                TextFormField(
                                  controller: emailCtrl,
                                  decoration: const InputDecoration(labelText: 'อีเมลส่วนตัว', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: phoneCtrl,
                                  maxLength: 10,
                                  keyboardType: TextInputType.phone,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: const InputDecoration(labelText: 'เบอร์โทรศัพท์ (10 หลัก)', border: OutlineInputBorder(), counterText: '', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextFormField(
                                  controller: emailCtrl,
                                  decoration: const InputDecoration(labelText: 'อีเมลส่วนตัว', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: registeredAddressCtrl,
                        minLines: 2,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        decoration: const InputDecoration(
                          labelText: 'ที่อยู่ตามทะเบียนบ้าน *', 
                          border: OutlineInputBorder(), 
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                        onChanged: (val) {
                          if (isSameAddress) {
                            setState(() {
                              contactAddressCtrl.text = val;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 6),

                      Row(
                        children: [
                          Checkbox(
                            value: isSameAddress,
                            activeColor: const Color(0xFF1B5E20),
                            onChanged: (val) {
                              setState(() {
                                isSameAddress = val ?? false;
                                if (isSameAddress) {
                                  contactAddressCtrl.text = registeredAddressCtrl.text;
                                }
                              });
                            },
                          ),
                          const Text('ใช้ที่อยู่เดียวกับทะเบียนบ้าน', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                        ],
                      ),
                      const SizedBox(height: 4),

                      TextFormField(
                        controller: contactAddressCtrl,
                        readOnly: isSameAddress,
                        minLines: 2,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        decoration: InputDecoration(
                          labelText: 'ที่อยู่ปัจจุบันที่ติดต่อได้ *', 
                          border: const OutlineInputBorder(), 
                          filled: isSameAddress,
                          fillColor: isSameAddress ? const Color(0xFFF1F5F9) : null,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                        validator: (val) => !isSameAddress && (val == null || val.trim().isEmpty) ? 'กรุณากรอกที่อยู่ปัจจุบัน' : null,
                      ),
                      const Divider(height: 32),

                      const Text('3. ข้อมูลการบรรจุ อายุงาน', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final workBtn = OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 48),
                              side: const BorderSide(color: Color(0xFF1B5E20)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(Icons.work_history_outlined, size: 17, color: Color(0xFF1B5E20)),
                            label: Text(
                              selectedWorkStartDate == null
                                  ? 'เลือกวันที่เริ่มปฏิบัติงาน (วันบรรจุ) *'
                                  : 'เริ่มงาน: ${selectedWorkStartDate!.day}/${selectedWorkStartDate!.month}/${selectedWorkStartDate!.year + 543}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20)),
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: _pickWorkStartDate,
                          );
                          final workBox = Container(
                            width: double.infinity,
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.teal.shade200),
                              borderRadius: BorderRadius.circular(8),
                              color: Colors.teal.shade50.withValues(alpha: 0.5),
                            ),
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'อายุงาน: $calculatedWorkYears ปี $calculatedWorkMonths เดือน',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.teal.shade900),
                            ),
                          );
                          if (constraints.maxWidth < 460) {
                            return Column(
                              children: [
                                workBtn,
                                const SizedBox(height: 8),
                                workBox,
                              ],
                            );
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
                        initialValue: kTypeOptions.contains(type) ? type : kTypeOptions.first,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'ประเภทบุคลากร *',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                        items: kTypeOptions.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => type = val);
                        },
                      ),
                      if (type == 'พนักงานประจำมหาวิทยาลัย' || type == 'พนักงานอัตราจ้าง') ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: kContractBudgetSources.contains(contractBudgetSource) ? contractBudgetSource : kContractBudgetSources.first,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'แหล่งงบประมาณ (งบแผ่นดิน / งบรายได้) *',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          ),
                          items: kContractBudgetSources.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => contractBudgetSource = val);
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
                          if (val != null) setState(() => department = val);
                        },
                      ),
                      const SizedBox(height: 10),

                      DropdownButtonFormField<String>(
                        initialValue: kAcademicTrackOptions.contains(academicTrack) ? academicTrack : kAcademicTrackOptions.first,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'วิชาการ (สอน/สนับสนุน) *',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                        items: kAcademicTrackOptions.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => academicTrack = val);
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
                          fillColor: Color(0xFFF1F5F9),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                      ),

                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1B5E20),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(double.infinity, 50),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.save_rounded, size: 20),
                        label: Text(
                          isSaving ? 'กำลังประมวลผล...' : 'บันทึกการแก้ไขข้อมูล', 
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        onPressed: isSaving ? null : _saveUpdatedProfile,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RegisterProfilePage extends StatefulWidget {
  const RegisterProfilePage({super.key});

  @override
  State<RegisterProfilePage> createState() => _RegisterProfilePageState();
}

class _RegisterProfilePageState extends State<RegisterProfilePage> {
  final _formKey = GlobalKey<FormState>();

  String title = 'อาจารย์';
  String titleEn = 'Lect.';
  String nationality = 'ไทย';

  String type = 'ข้าราชการ';
  String contractBudgetSource = 'งบประมาณแผ่นดิน';

  String academicTrack = 'สอน';
  final String faculty = 'คณะศิลปศาสตร์และวิทยาศาสตร์';
  String department = kFacultyDepartments.first;

  List<String> selectedPositions = ['อาจารย์'];

  final firstNameCtrl = TextEditingController();
  final lastNameCtrl = TextEditingController();
  final firstNameEnCtrl = TextEditingController();
  final lastNameEnCtrl = TextEditingController();
  final employeeIdCtrl = TextEditingController();
  final idCardOrPassportCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final registeredAddressCtrl = TextEditingController();
  final contactAddressCtrl = TextEditingController();
  final emailCtrl = TextEditingController();

  bool isSameAddress = false;

  DateTime? selectedBirthDate;
  int? calculatedAge;
  DateTime? selectedWorkStartDate;
  int calculatedWorkYears = 0;
  int calculatedWorkMonths = 0;
  bool isSaving = false;

  void _pickBirthDate() async {
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('th', 'TH'),
      initialDate: DateTime(1995, 1, 1),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        selectedBirthDate = picked;
        final today = DateTime.now();
        int age = today.year - picked.year;
        if (today.month < picked.month || (today.month == picked.month && today.day < picked.day)) {
          age--;
        }
        calculatedAge = age;
      });
    }
  }

  void _pickWorkStartDate() async {
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('th', 'TH'),
      initialDate: selectedWorkStartDate ?? DateTime.now(),
      firstDate: DateTime(1975),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        selectedWorkStartDate = picked;
        final dur = calculateWorkDuration(picked);
        calculatedWorkYears = dur['years'] ?? 0;
        calculatedWorkMonths = dur['months'] ?? 0;
      });
    }
  }

  void _saveRegistration() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => isSaving = true);

    final birthStr = selectedBirthDate == null ? '' : '${selectedBirthDate!.day}/${selectedBirthDate!.month}/${selectedBirthDate!.year}';
    final ageStr = calculatedAge?.toString() ?? '';
    final empId = employeeIdCtrl.text.trim();
    final regAddr = registeredAddressCtrl.text.trim();
    final contactAddr = isSameAddress ? regAddr : contactAddressCtrl.text.trim();

    final bool isUniversityStaff = type == 'พนักงานประจำมหาวิทยาลัย';
    final bool isContractStaff = type == 'พนักงานอัตราจ้าง';
    final savedType = (isUniversityStaff || isContractStaff) ? '$type ($contractBudgetSource)' : type;

    // 🌟 กำหนดสิทธิ์เริ่มต้นเป็น 'อาจารย์' เสมอโดยอัตโนมัติ
    const String defaultRole = 'อาจารย์';
    const List<String> defaultRoles = ['อาจารย์'];
    final positionStr = selectedPositions.join(', ');

    final String? workStartIso = selectedWorkStartDate == null
        ? null
        : '${selectedWorkStartDate!.year.toString().padLeft(4, '0')}-${selectedWorkStartDate!.month.toString().padLeft(2, '0')}-${selectedWorkStartDate!.day.toString().padLeft(2, '0')}';

    final entitlement = calculateVacationEntitlement(
      workStartDate: selectedWorkStartDate,
      workYears: calculatedWorkYears,
      workMonths: calculatedWorkMonths,
    );
    final int initialQuota = entitlement['quota'] ?? 10;

    try {
      await supabase.from('profiles').upsert({
        'id': empId,
        'role': defaultRole,
        'roles': defaultRoles,
        'title': title,
        'title_en': titleEn,
        'first_name': firstNameCtrl.text.trim(),
        'last_name': lastNameCtrl.text.trim(),
        'first_name_en': firstNameEnCtrl.text.trim(),
        'last_name_en': lastNameEnCtrl.text.trim(),
        'nationality': nationality,
        'id_card_or_passport': idCardOrPassportCtrl.text.trim(),
        'birth_date': birthStr,
        'age': ageStr,
        if (workStartIso != null) 'work_start_date': workStartIso,
        'work_years': calculatedWorkYears,
        'work_months': calculatedWorkMonths,
        'phone': phoneCtrl.text.trim(),
        'address': regAddr,
        'registered_address': regAddr,
        'contact_address': contactAddr,
        'email': emailCtrl.text.trim(),
        'position': positionStr,
        'positions': selectedPositions,
        'department': department,
        'type': savedType,
        'faculty': faculty,
        'academic_track': academicTrack,
        'is_active': true,
      });

      await supabase.from('leave_stats').upsert({
        'user_id': empId,
        'sick_count': 0,
        'sick_days': 0,
        'personal_count': 0,
        'personal_days': 0,
        'vacation_accumulated': 0,
        'vacation_quota': initialQuota,
        'vacation_used': 0,
      });

      await SupabaseDataService.fetchUserProfile(empId);

      if (mounted) {
        showAppSnackBar(context, message: 'ลงทะเบียนข้อมูลสำเร็จ');
        Navigator.pushReplacement(
          context,
          createModernRoute(const MainDashboard(initialIndex: 0)),
        );
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, message: 'เกิดข้อผิดพลาดในการบันทึก: $e', isError: true);
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: buildCustomFormAppBar(
        context: context,
        title: 'ลงทะเบียนข้อมูลบุคลากร',
        subtitle: 'ระบบสารสนเทศบุคลากรระดับคณะ • มหาวิทยาลัยราชภัฏชัยภูมิ',
        icon: Icons.app_registration_rounded,
        gradientColors: const [Color(0xFF1B5E20), Color(0xFF2E7D32)],
        badgeText: 'ลงทะเบียนแรกเข้า',
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Form(
              key: _formKey,
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('ข้อมูลประวัติบุคลากรแรกเข้า', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                      const SizedBox(height: 2),
                      const Text('กรุณากรอกข้อมูลส่วนบุคคลและข้อมูลตำแหน่งงานให้ครบถ้วน', style: TextStyle(color: Colors.grey, fontSize: 12.5)),
                      const Divider(height: 24),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 500;
                          final safeTitle = kThaiTitles.contains(title) ? title : kThaiTitles.first;
                          final titleField = DropdownButtonFormField<String>(
                            initialValue: safeTitle,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'คำนำหน้า (TH)', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                            items: kThaiTitles.map((th) => DropdownMenuItem(value: th, child: Text(th, overflow: TextOverflow.ellipsis))).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  title = val;
                                  titleEn = kTitleMapping[val] ?? '';
                                });
                              }
                            },
                          );

                          final fNameField = TextFormField(
                            controller: firstNameCtrl,
                            decoration: const InputDecoration(labelText: 'ชื่อ (ภาษาไทย) *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            validator: (val) => val == null || val.isEmpty ? 'กรุณากรอกชื่อ' : null,
                          );

                          final lNameField = TextFormField(
                            controller: lastNameCtrl,
                            decoration: const InputDecoration(labelText: 'นามสกุล (ภาษาไทย) *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            validator: (val) => val == null || val.isEmpty ? 'กรุณากรอกนามสกุล' : null,
                          );

                          if (isNarrow) {
                            return Column(
                              children: [
                                titleField,
                                const SizedBox(height: 10),
                                fNameField,
                                const SizedBox(height: 10),
                                lNameField,
                              ],
                            );
                          }
                          return Row(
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
                      const SizedBox(height: 10),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 500;
                          final titleEnField = TextFormField(
                            initialValue: titleEn,
                            key: ValueKey(titleEn),
                            readOnly: true,
                            decoration: const InputDecoration(labelText: 'Title (EN)', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF5F5F5), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                          );

                          final fNameEnField = TextFormField(
                            controller: firstNameEnCtrl,
                            decoration: const InputDecoration(labelText: 'First Name (EN)', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                          );

                          final lNameEnField = TextFormField(
                            controller: lastNameEnCtrl,
                            decoration: const InputDecoration(labelText: 'Last Name (EN)', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                          );

                          if (isNarrow) {
                            return Column(
                              children: [
                                titleEnField,
                                const SizedBox(height: 10),
                                fNameEnField,
                                const SizedBox(height: 10),
                                lNameEnField,
                              ],
                            );
                          }
                          return Row(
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
                        onPositionsChanged: (list) => setState(() => selectedPositions = list),
                      ),
                      const SizedBox(height: 10),
                      
                      TextFormField(
                        controller: employeeIdCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(
                          labelText: 'รหัสพนักงาน *', 
                          border: OutlineInputBorder(), 
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                        validator: (val) => val == null || val.isEmpty ? 'กรุณาระบุรหัสพนักงาน' : null,
                      ),
                      const SizedBox(height: 10),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 480;
                          final safeNat = (nationality == 'ต่างชาติ') ? 'ต่างชาติ' : 'ไทย';
                          final natField = DropdownButtonFormField<String>(
                            initialValue: safeNat,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'สัญชาติ', 
                              border: OutlineInputBorder(), 
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                            ),
                            items: const ['ไทย', 'ต่างชาติ'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  nationality = val;
                                  idCardOrPassportCtrl.clear();
                                });
                              }
                            },
                          );

                          final idField = SquareBoxIdInput(
                            controller: idCardOrPassportCtrl,
                            isThai: nationality == 'ไทย',
                            validator: (val) {
                              if (val == null || val.isEmpty) return 'กรุณาระบุเลขเอกสาร';
                              if (nationality == 'ไทย' && val.length != 13) return 'กรุณากรอกเลขบัตรประชาชนให้ครบ 13 หลัก';
                              return null;
                            },
                          );

                          if (isNarrow) {
                            return Column(
                              children: [
                                natField,
                                const SizedBox(height: 10),
                                idField,
                              ],
                            );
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
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              icon: const Icon(Icons.calendar_month, size: 16),
                              label: Text(
                                selectedBirthDate == null
                                    ? 'เลือกวันเกิด'
                                    : 'วันเกิด: ${selectedBirthDate!.day}/${selectedBirthDate!.month}/${selectedBirthDate!.year}',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              onPressed: _pickBirthDate,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: Container(
                              height: 48,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8), color: Colors.grey.shade50),
                              alignment: Alignment.centerLeft,
                              child: Text(
                                calculatedAge == null ? 'อายุ: - ปี' : 'อายุ: $calculatedAge ปี',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth < 460) {
                            return Column(
                              children: [
                                TextFormField(
                                  controller: phoneCtrl,
                                  maxLength: 10,
                                  keyboardType: TextInputType.phone,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: const InputDecoration(labelText: 'เบอร์โทรศัพท์ (10 หลัก) *', border: OutlineInputBorder(), counterText: '', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                  validator: (val) => val == null || val.isEmpty ? 'กรุณากรอกเบอร์โทร' : null,
                                ),
                                const SizedBox(height: 10),
                                TextFormField(
                                  controller: emailCtrl,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: const InputDecoration(labelText: 'อีเมลส่วนตัว *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) return 'กรุณากรอกอีเมล';
                                    if (!val.contains('@')) return 'รูปแบบอีเมลไม่ถูกต้อง';
                                    return null;
                                  },
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: phoneCtrl,
                                  maxLength: 10,
                                  keyboardType: TextInputType.phone,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: const InputDecoration(labelText: 'เบอร์โทรศัพท์ (10 หลัก) *', border: OutlineInputBorder(), counterText: '', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                  validator: (val) => val == null || val.isEmpty ? 'กรุณากรอกเบอร์โทร' : null,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextFormField(
                                  controller: emailCtrl,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: const InputDecoration(labelText: 'อีเมลส่วนตัว *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) return 'กรุณากรอกอีเมล';
                                    if (!val.contains('@')) return 'รูปแบบอีเมลไม่ถูกต้อง';
                                    return null;
                                  },
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: registeredAddressCtrl,
                        minLines: 2,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        decoration: const InputDecoration(
                          labelText: 'ที่อยู่ตามทะเบียนบ้าน *', 
                          border: OutlineInputBorder(), 
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                        onChanged: (val) {
                          if (isSameAddress) {
                            setState(() {
                              contactAddressCtrl.text = val;
                            });
                          }
                        },
                        validator: (val) => val == null || val.trim().isEmpty ? 'กรุณากรอกที่อยู่ตามทะเบียนบ้าน' : null,
                      ),
                      const SizedBox(height: 6),

                      Row(
                        children: [
                          Checkbox(
                            value: isSameAddress,
                            activeColor: const Color(0xFF1B5E20),
                            onChanged: (val) {
                              setState(() {
                                isSameAddress = val ?? false;
                                if (isSameAddress) {
                                  contactAddressCtrl.text = registeredAddressCtrl.text;
                                }
                              });
                            },
                          ),
                          const Text('ใช้ที่อยู่เดียวกับทะเบียนบ้าน', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                        ],
                      ),
                      const SizedBox(height: 4),

                      TextFormField(
                        controller: contactAddressCtrl,
                        readOnly: isSameAddress,
                        minLines: 2,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        decoration: InputDecoration(
                          labelText: 'ที่อยู่ปัจจุบันที่ติดต่อได้ *', 
                          border: const OutlineInputBorder(), 
                          filled: isSameAddress,
                          fillColor: isSameAddress ? const Color(0xFFF1F5F9) : null,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                        validator: (val) => !isSameAddress && (val == null || val.trim().isEmpty) ? 'กรุณากรอกที่อยู่ปัจจุบัน' : null,
                      ),
                      const Divider(height: 32),
                      const Text('ข้อมูลการบรรจุ อายุงาน', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                      const SizedBox(height: 12),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          final workBtn = OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 48),
                              side: const BorderSide(color: Color(0xFF1B5E20)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(Icons.work_history_outlined, size: 17, color: Color(0xFF1B5E20)),
                            label: Text(
                              selectedWorkStartDate == null
                                  ? 'เลือกวันที่เริ่มปฏิบัติงาน (วันบรรจุ) *'
                                  : 'เริ่มงาน: ${selectedWorkStartDate!.day}/${selectedWorkStartDate!.month}/${selectedWorkStartDate!.year + 543}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20)),
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: _pickWorkStartDate,
                          );
                          final workBox = Container(
                            width: double.infinity,
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.teal.shade200),
                              borderRadius: BorderRadius.circular(8),
                              color: Colors.teal.shade50.withValues(alpha: 0.5),
                            ),
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'อายุงาน: $calculatedWorkYears ปี $calculatedWorkMonths เดือน',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.teal.shade900),
                            ),
                          );
                          if (constraints.maxWidth < 460) {
                            return Column(
                              children: [
                                workBtn,
                                const SizedBox(height: 8),
                                workBox,
                              ],
                            );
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
                        initialValue: kTypeOptions.contains(type) ? type : kTypeOptions.first,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'ประเภทบุคลากร *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                        items: kTypeOptions.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                        onChanged: (val) => setState(() => type = val!),
                      ),
                      if (type == 'พนักงานประจำมหาวิทยาลัย' || type == 'พนักงานอัตราจ้าง') ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: kContractBudgetSources.contains(contractBudgetSource) ? contractBudgetSource : kContractBudgetSources.first,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'แหล่งงบประมาณ (งบแผ่นดิน / งบรายได้) *',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          ),
                          items: kContractBudgetSources.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                          onChanged: (val) => setState(() => contractBudgetSource = val!),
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
                          if (val != null) setState(() => department = val);
                        },
                      ),
                      const SizedBox(height: 10),

                      DropdownButtonFormField<String>(
                        initialValue: kAcademicTrackOptions.contains(academicTrack) ? academicTrack : kAcademicTrackOptions.first,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'วิชาการ (สอน/สนับสนุน) *', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                        items: kAcademicTrackOptions.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                        onChanged: (val) => setState(() => academicTrack = val!),
                      ),
                      const SizedBox(height: 10),

                      TextFormField(
                        initialValue: faculty,
                        readOnly: true,
                        decoration: const InputDecoration(labelText: 'สังกัด (ล็อกโดยระบบ)', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F5F9), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                      ),

                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1B5E20),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(double.infinity, 50),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.check_circle_outline_rounded, size: 20),
                        label: Text(
                          isSaving ? 'กำลังบันทึกข้อมูล...' : 'บันทึกข้อมูลและเข้าสู่ระบบ', 
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        onPressed: isSaving ? null : _saveRegistration,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}