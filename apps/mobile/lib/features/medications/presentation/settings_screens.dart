import 'package:material_ui/material_ui.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/calendar/persian_date.dart';
import '../../../core/ui/app_design.dart';
import '../../../core/ui/redesign_widgets.dart';

class ProfilesScreen extends StatelessWidget {
  const ProfilesScreen({super.key, required this.profiles, required this.activeId,
    required this.onSelect, required this.onAdd, this.onRename});

  final List<Profile> profiles;
  final String activeId;
  final Future<void> Function(String) onSelect;
  final Future<void> Function() onAdd;
  final Future<void> Function(String, String)? onRename;

  Future<void> _rename(BuildContext context, Profile profile) async {
    var name = profile.displayName;
    final result = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('ویرایش نام پروفایل'),
      content: TextFormField(initialValue: name, maxLength: 80, maxLines: 1,
        onChanged: (v) => name = v, decoration: const InputDecoration(labelText: 'نام پروفایل')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
        FilledButton(onPressed: () { if (name.trim().isNotEmpty) Navigator.pop(ctx, name.trim()); }, child: const Text('ذخیره'))]));
    if (result == null || !context.mounted) return;
    try {
      await onRename!(profile.id, result);
      if (context.mounted) Navigator.pop(context);
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('نام ذخیره نشد: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.surface(context, AppColors.background),
    appBar: AppBar(title: const Text('پروفایل‌ها')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      AppPanel(color: AppColors.mint, child: AppSoftHeader(title: 'پروفایل‌های محلی', icon: Icons.shield_outlined,
        subtitle: '${profiles.length} پروفایل · اطلاعات هر پروفایل جداگانه نگهداری می‌شود.')),
      const SizedBox(height: 16),
      for (final profile in profiles)
        Padding(padding: const EdgeInsets.only(bottom: 9), child: AppPanel(
          padding: EdgeInsets.zero,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            leading: CircleAvatar(backgroundColor: profile.id == activeId
                ? AppPalette.brand(context) : AppPalette.tint(context),
              foregroundColor: profile.id == activeId ? Colors.white : AppPalette.brandInk(context),
              child: Text(PersianDate.displayDigits(profile.displayName).characters.first)),
            title: Text(PersianDate.displayDigits(profile.displayName), style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(profile.id == activeId ? 'پروفایل فعلی' :
              profile.kind == 'self' ? 'برای خودم' : 'تحت مدیریت من'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (onRename != null) IconButton(tooltip: 'ویرایش نام ${profile.displayName}',
                onPressed: () => _rename(context, profile), icon: const Icon(Icons.edit_outlined)),
              Icon(profile.id == activeId ? Icons.check_circle : Icons.radio_button_unchecked,
                color: profile.id == activeId ? AppPalette.brandInk(context) : AppPalette.ink(context, AppColors.muted)),
            ]),
            onTap: profile.id == activeId ? null : () async {
              await onSelect(profile.id);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        )),
      const SizedBox(height: 10),
      AppGradientButton(label: 'افزودن پروفایل', icon: Icons.person_add_alt_1_outlined,
        onPressed: () async {
          await onAdd();
          if (context.mounted) Navigator.pop(context);
        }),
    ]),
  );
}

class ReminderSettingsScreen extends StatefulWidget {
  const ReminderSettingsScreen({super.key, required this.initiallyEnabled,
    required this.onEnable, required this.onDisable, required this.onTest,
    this.errorMessage, required this.available, this.onOpenDeviceSettings});

  final bool initiallyEnabled;
  final bool available;
  final Future<void> Function() onEnable;
  final Future<void> Function() onDisable;
  final Future<void> Function() onTest;
  final String? errorMessage;
  final VoidCallback? onOpenDeviceSettings;

  @override
  State<ReminderSettingsScreen> createState() => _ReminderSettingsScreenState();
}

class _ReminderSettingsScreenState extends State<ReminderSettingsScreen> {
  late bool _enabled;
  bool _busy = false;
  String? _actionError;
  @override
  void initState() {
    super.initState();
    _enabled = widget.initiallyEnabled;
  }

  Future<void> _change(bool enable) async {
    setState(() { _busy = true; _actionError = null; });
    try {
      if (enable) { await widget.onEnable(); } else { await widget.onDisable(); }
      if (mounted) setState(() => _enabled = enable);
    } catch (error) {
      if (mounted) setState(() => _actionError = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.surface(context, AppColors.background),
    appBar: AppBar(title: const Text('یادآوری‌ها')),
    body: ListView(padding: const EdgeInsets.all(15), children: [
      AppPanel(color: AppColors.mint, child: AppSoftHeader(title: _enabled ? 'مجوز اعلان‌ها: فعال' : 'مجوز اعلان‌ها: غیرفعال',
        subtitle: _enabled ? 'یادآور مصرف در برنامه فعال است؛ مجوز دستگاه نیز لازم است.' : 'برای دریافت اعلان، یادآورها را فعال کنید.',
        icon: _enabled ? Icons.check_circle_outline : Icons.notifications_off_outlined)),
      const SizedBox(height: 15),
      AppPanel(padding: EdgeInsets.zero, child: Column(children: [
        SwitchListTile.adaptive(
          secondary: const AppIconTile(Icons.medication_outlined),
          title: const Text('یادآوری مصرف', style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: const Text('اعلان برای نوبت‌های مصرف داروها'),
          value: _enabled, onChanged: !_busy && widget.available ? _change : null),
        const Divider(height: 1),
        ListTile(leading: const AppIconTile(Icons.calendar_month_outlined),
          title: const Text('تنظیمات یادآوری'),
          subtitle: const Text('زمان‌بندی طبق برنامه داروهای هر پروفایل'),
          trailing: const Icon(Icons.info_outline),
          onTap: () => showDialog<void>(context: context, builder: (ctx) => AlertDialog(
            title: const Text('تنظیمات یادآوری'),
            content: const Text('ساعت، متن و نوع یادآور هر دارو در ویرایش همان دارو تنظیم می‌شود. اعلان پیگیری و ویزیت از بخش پیگیری‌ها مدیریت می‌شود.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('متوجه شدم'))]))),
        const Divider(height: 1),
        ListTile(leading: const AppIconTile(Icons.battery_std_outlined),
          title: const Text('بررسی تنظیمات باتری'),
          subtitle: const Text('از اطلاعات برنامه در اندروید، باتری و مجوزها را بررسی کنید.'),
          trailing: widget.onOpenDeviceSettings == null ? null : const Icon(Icons.open_in_new),
          onTap: widget.onOpenDeviceSettings),
      ])),
      const SizedBox(height: 20),
      OutlinedButton.icon(onPressed: _enabled && !_busy ? () async {
          try { await widget.onTest(); } catch (e) { if (mounted) setState(() => _actionError = '$e'); }
        } : null,
        icon: const Icon(Icons.play_arrow_rounded),
        label: const Text('تست اعلان — 5 ثانیه دیگر')),
      if (_enabled) TextButton.icon(onPressed: _busy ? null : () => _change(false),
        icon: const Icon(Icons.notifications_off_outlined),
        label: const Text('خاموش کردن یادآورها')),
      if (_actionError != null || widget.errorMessage != null)
        AppPanel(color: AppPalette.warningSurface, child: Text(_actionError ?? widget.errorMessage!,
          style: TextStyle(color: AppPalette.alertInk(context, false)))),
      const SizedBox(height: 12),
      const AppSoftHeader(title: 'یادآوری، جایگزین مراقبت پزشکی نیست',
        subtitle: 'نمایش اعلان به تنظیمات دستگاه و مجوزهای سیستم بستگی دارد.',
        icon: Icons.info_outline),
    ]),
  );
}

class KeyboardHelpScreen extends StatelessWidget {
  const KeyboardHelpScreen({super.key, required this.onOpenSettings});
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.surface(context, AppColors.background),
    appBar: AppBar(title: const Text('تنظیمات زبان و صفحه‌کلید')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const AppSoftHeader(title: 'ورود متن فارسی', icon: Icons.keyboard_outlined,
        subtitle: 'راهنمای فعال‌کردن کیبورد فارسی'),
      const SizedBox(height: 14),
      const AppPanel(child: Text('فیلدهای برنامه فارسی را می‌پذیرند. '
        'اگر فقط انگلیسی می‌بینید، زبان فارسی را در تنظیمات کیبورد فعال کنید. '
        'در Gboard، پس از افزودن فارسی، با نگه‌داشتن کلید فاصله زبان را عوض کنید.')),
      const SizedBox(height: 12),
      const AppPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('1. زبان فارسی را به صفحه‌کلید اضافه کنید.'), SizedBox(height: 8),
        Text('2. با کلید تغییر زبان، فارسی را انتخاب کنید.'), SizedBox(height: 8),
        Text('3. اعداد فارسی ورودی به اعداد انگلیسی تبدیل می‌شوند.'),
      ])),
      const SizedBox(height: 17),
      AppGradientButton(label: 'بازکردن تنظیمات زبان کیبورد',
        icon: Icons.keyboard_outlined, onPressed: onOpenSettings),
    ]),
  );
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, required this.buildNumber});
  final String buildNumber;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.surface(context, AppColors.background),
    appBar: AppBar(title: const Text('درباره برنامه')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      AppWaveBanner(child: Row(children: [
        const MedicineArtwork(seed: 'همراه دارو', size: 54), const SizedBox(width: 12),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('همراه دارو', style: TextStyle(fontSize: 20, color: Colors.white, fontWeight: FontWeight.w900)),
          Text('مدیریت دارو، موجودی و پیگیری سلامت', style: TextStyle(color: Colors.white70)),
        ])),
      ])),
      const SizedBox(height: 13),
      AppPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('نسخهٔ آزمایشی 0.3.0',
          style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 5),
        Text(buildNumber == 'محلی' ? 'ساخت محلی' : 'شماره ساخت آزمایشی: CI$buildNumber'),
        const SizedBox(height: 12),
        const Text('اطلاعات روی همین دستگاه ذخیره می‌شوند. حساب آنلاین، '
          'همگام‌سازی و بازیابی فایل پشتیبان هنوز فعال نیستند. '
          'این برنامه جایگزین توصیه پزشک یا داروساز نیست.'),
      ])),
    ]),
  );
}


class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('راهنما')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const AppSoftHeader(title: 'چطور از همراه دارو استفاده کنم؟',
        subtitle: 'راهنمای سریع امکانات برنامه', icon: Icons.help_outline),
      const SizedBox(height: 12),
      for (final item in const [
        ('ثبت دارو و برنامه مصرف', 'در داروها، افزودن دارو را انتخاب کنید. واحد، زمان مصرف و بسته‌های موجودی را مطابق نسخه ثبت کنید.', Icons.medication_outlined),
        ('ثبت مصرف یا اصلاح سابقه', 'در امروز، نوبت را باز کنید و وضعیت واقعی مصرف را ثبت کنید. برای روزهای گذشته از بررسی نوبت‌ها استفاده کنید.', Icons.calendar_month_outlined),
        ('موجودی و انقضا', 'در جزئیات دارو بسته‌های معتبر را انتخاب کنید. هشدار کمبود و انقضا را بررسی کنید؛ هشدار به معنی تغییر درمان نیست.', Icons.inventory_2_outlined),
        ('سلامت و گزارش پزشک', 'شاخص موردنظر را انتخاب و اندازه‌گیری واقعی را ذخیره کنید. گزارش PDF یا CSV را فقط با گیرنده موردنظر به اشتراک بگذارید.', Icons.monitor_heart_outlined),
        ('مدیریت خانواده', 'از پروفایل‌ها فرد موردنظر را انتخاب کنید. سوابق هر شخص جدا نگهداری می‌شود.', Icons.people_outline),
        ('پشتیبان و یادآورها', 'از بیشتر، یادآورها را با مجوز اندروید فعال کنید. فایل پشتیبان رمزدار بسازید؛ بازیابی در نسخه بتا فعال نیست.', Icons.lock_outline),
      ])
        Padding(padding: const EdgeInsets.only(bottom: 9), child: AppPanel(padding: EdgeInsets.zero,
          child: ExpansionTile(leading: AppIconTile(item.$3), title: Text(item.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 15),
            children: [Text(item.$2)]))),
    ]),
  );
}
