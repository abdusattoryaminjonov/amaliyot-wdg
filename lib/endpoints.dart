import 'package:material_ui/material_ui.dart';

/// Elementga bog'liq ichki endpoint, masalan /internships/{id}/tasks
class SubEndpoint {
  const SubEndpoint(this.suffix, this.label, this.icon);
  final String suffix, label;
  final IconData icon;
}

class EndpointDef {
  const EndpointDef(this.path, this.label, this.icon, this.group,
      {this.detail = false, this.subs = const [], this.searchable = false});
  final String path, label, group;
  final IconData icon;
  final bool detail; // /path/{id} mavjud
  final bool searchable;
  final List<SubEndpoint> subs;
}

/// https://amaliyot.uznpu.uz/ai/api/ dagi barcha GET endpointlar
const endpoints = <EndpointDef>[
  // Tuzilma
  EndpointDef('/hierarchy', 'Tuzilma daraxti', Icons.account_tree_rounded, 'Tuzilma'),
  EndpointDef('/academic-years', "O'quv yillari", Icons.calendar_month_rounded, 'Tuzilma'),
  EndpointDef('/faculties', 'Fakultetlar', Icons.account_balance_rounded, 'Tuzilma', searchable: true),
  EndpointDef('/departments', 'Kafedralar', Icons.domain_rounded, 'Tuzilma', searchable: true),
  EndpointDef('/specialities', 'Mutaxassisliklar', Icons.category_rounded, 'Tuzilma', searchable: true),
  EndpointDef('/groups', 'Guruhlar', Icons.groups_rounded, 'Tuzilma', searchable: true),
  EndpointDef('/subjects', 'Fanlar', Icons.menu_book_rounded, 'Tuzilma', searchable: true),
  EndpointDef('/teachers', "O'qituvchilar", Icons.co_present_rounded, 'Tuzilma', searchable: true),

  // Amaliyot
  EndpointDef('/internships', 'Amaliyotlar', Icons.work_history_rounded, 'Amaliyot',
      detail: true,
      searchable: true,
      subs: [
        SubEndpoint('segments', 'Bosqichlar', Icons.view_timeline_rounded),
        SubEndpoint('tasks', 'Topshiriqlar', Icons.checklist_rounded),
        SubEndpoint('schedule', 'Kunlar jadvali', Icons.event_note_rounded),
      ]),
  EndpointDef('/segments', 'Bosqichlar', Icons.view_timeline_rounded, 'Amaliyot'),
  EndpointDef('/tasks', 'Vazifalar', Icons.checklist_rounded, 'Amaliyot', searchable: true),
  EndpointDef('/companies', 'Amaliyot joylari', Icons.apartment_rounded, 'Amaliyot', detail: true, searchable: true),
  EndpointDef('/locations', 'Joylashuvlar', Icons.place_rounded, 'Amaliyot'),
  EndpointDef('/quotas', 'Kvotalar', Icons.pie_chart_outline_rounded, 'Amaliyot'),
  EndpointDef('/student-quotas', 'Talaba–kvota', Icons.link_rounded, 'Amaliyot'),
  EndpointDef('/placements', 'Biriktirishlar', Icons.assignment_ind_rounded, 'Amaliyot', searchable: true),
  EndpointDef('/dual-education', "Dual ta'lim arizalari", Icons.handshake_rounded, 'Amaliyot', searchable: true),
  EndpointDef('/holidays', 'Bayram kunlari', Icons.celebration_rounded, 'Amaliyot'),

  // Talabalar
  EndpointDef('/students', 'Talabalar', Icons.school_rounded, 'Talabalar',
      detail: true,
      searchable: true,
      subs: [
        SubEndpoint('summary', 'Hisobot', Icons.summarize_rounded),
        SubEndpoint('internships', 'Amaliyotlari', Icons.work_history_rounded),
        SubEndpoint('attendance', 'Davomati', Icons.how_to_reg_rounded),
        SubEndpoint('tasks', 'Topshiriqlari', Icons.task_alt_rounded),
      ]),
  EndpointDef('/attendance', 'Davomat', Icons.how_to_reg_rounded, 'Talabalar'),
  EndpointDef('/submissions', 'Topshiriq javoblari', Icons.upload_file_rounded, 'Talabalar', searchable: true),

  // Hisobotlar
  EndpointDef('/reports/attendance', 'Davomat hisoboti', Icons.insert_chart_rounded, 'Hisobotlar'),
  EndpointDef('/reports/tasks', 'Topshiriqlar hisoboti', Icons.assessment_rounded, 'Hisobotlar'),
  EndpointDef('/reports/risk', 'Xavf hisoboti', Icons.warning_amber_rounded, 'Hisobotlar'),

  // Tizim
  EndpointDef('/meta', 'API katalogi', Icons.info_outline_rounded, 'Tizim'),
];

EndpointDef? endpointByPath(String path) {
  for (final e in endpoints) {
    if (e.path == path) return e;
  }
  return null;
}
