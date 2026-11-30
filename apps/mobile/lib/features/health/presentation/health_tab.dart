import 'package:material_ui/material_ui.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/calendar/persian_date.dart';
import '../../../core/ui/english_digits_input_formatter.dart';
import '../../../core/calendar/persian_date_picker.dart';
import '../../../core/ui/app_design.dart';
import '../../../core/ui/app_choice_field.dart';
import '../../../core/ui/redesign_widgets.dart';
import '../data/health_repository.dart';
import '../domain/health_metric.dart';
import 'health_chart.dart';
import 'health_report_screen.dart';

class HealthTab extends StatefulWidget {
  const HealthTab({super.key, required this.profile, required this.repository,
    this.onOpenCareHub, this.onOpenCareSection});

  final Profile profile;
  final HealthRepository repository;
  final VoidCallback? onOpenCareHub;
  final ValueChanged<int>? onOpenCareSection;

  @override
  State<HealthTab> createState() => _HealthTabState();
}

class _HealthTabState extends State<HealthTab> {
  HealthMetric _metric = HealthMetric.pressure;
  int _days = 30;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<HealthMeasurement> _records = [];
  List<HealthMeasurement> _recentCombined = [];
  Map<HealthMetric, HealthMeasurement> _latest = {};
  String _historyQuery = '';
  bool _onlySelectedMetric = false;
  int _ticket = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(HealthTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id) {
      _records = [];
      _recentCombined = [];
      _latest = {};
      _historyQuery = '';
      _reload();
    }
  }

  Future<void> _reload() async {
    final ticket = ++_ticket;
    if (mounted) setState(() => _loading = true);
    try {
      final entries = await widget.repository.measurementsFor(
        profileId: widget.profile.id,
        metric: _metric,
        days: _days,
      );
      final all = await widget.repository.measurementsFor(profileId: widget.profile.id);
      final latest = <HealthMetric, HealthMeasurement>{};
      for (final record in all) {
        latest.putIfAbsent(HealthMetric.fromCode(record.metric), () => record);
      }
      final recent = all;
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _records = entries;
        _recentCombined = recent;
        _latest = latest;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _error = 'خواندن اندازه‌گیری‌ها ممکن نشد: $error';
        _loading = false;
      });
    }
  }

  Future<void> _edit([HealthMeasurement? original]) async {
    if (_busy) return;
    final profileId = widget.profile.id;
    final draft = await Navigator.of(context).push<HealthMeasurementDraft>(
      MaterialPageRoute(builder: (_) => _HealthEntryForm(
          initialMetric: original == null
              ? _metric
              : HealthMetric.fromCode(original.metric),
          original: original,
        )),
    );
    if (!mounted || draft == null) return;
    setState(() => _busy = true);
    try {
      if (original == null) {
        await widget.repository.addMeasurement(
          profileId: profileId,
          draft: draft,
        );
      } else {
        await widget.repository.correctMeasurement(
          profileId: profileId,
          measurementId: original.id,
          draft: draft,
        );
      }
      if (!mounted) return;
      setState(() => _metric = draft.metric);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('اندازه‌گیری ذخیره شد.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('ذخیره انجام نشد: $error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archive(HealthMeasurement record) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('بایگانی اندازه‌گیری'),
        content: const Text(
          'ثبت از فهرست فعال پنهان می‌شود؛ نسخه‌ها و سابقه اصلاح آن محفوظ می‌مانند.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('بایگانی'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _busy = true);
    try {
      await widget.repository.archiveMeasurement(
        profileId: widget.profile.id,
        measurementId: record.id,
      );
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ثبت بایگانی شد؛ سوابق محفوظ‌اند.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('بایگانی انجام نشد: $error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _history(HealthMeasurement record) async {
    try {
      final versions = await widget.repository.versionsFor(
        profileId: widget.profile.id,
        measurementId: record.id,
      );
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(
                  'تاریخچه اصلاحات',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                for (final v in versions)
                  ListTile(
                    title: Text(
                      'نسخه ${v.version} — ${switch (v.action) {
                        'created' => 'ایجاد',
                        'corrected' => 'اصلاح',
                        _ => 'بایگانی',
                      }}',
                    ),
                    subtitle: Text(
                      '${_reading(v.metric, v.primaryMilliunits, v.secondaryMilliunits)}\n'
                      'اندازه‌گیری: ${healthDateTimeLabel(v.observedAt)}\n'
                      'تغییر: ${healthDateTimeLabel(v.changedAt)}'
                      '${v.note == null || v.note!.isEmpty ? '' : '\nیادداشت: ${v.note}'}',
                    ),
                    isThreeLine: true,
                  ),
              ],
            ),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('خواندن تاریخچه ممکن نشد: $error')),
      );
    }
  }

  static String _reading(String metric, int first, int? second) {
    final type = HealthMetric.fromCode(metric);
    final value = HealthNumber.format(first);
    final extra = second == null ? '' : '/${HealthNumber.format(second)}';
    return PersianDate.displayDigits('$value$extra ${type.unit}');
  }

  @override
  Widget build(BuildContext context) => _healthDashboard(context);

  IconData _metricIcon(HealthMetric metric) => switch (metric) {
    HealthMetric.pressure => Icons.monitor_heart_outlined,
    HealthMetric.glucose => Icons.water_drop_outlined,
    HealthMetric.weight => Icons.monitor_weight_outlined,
    HealthMetric.pulse => Icons.favorite_border,
  };

  void _selectMetric(HealthMetric metric) {
    if (_metric == metric || _busy) return;
    setState(() { _metric = metric; _records = []; });
    _reload();
  }

  Widget _metricTile(HealthMetric metric) {
    final last = _latest[metric];
    final selected = _metric == metric;
    final value = last == null ? '—' :
      '${HealthNumber.format(last.primaryMilliunits)}${last.secondaryMilliunits == null ? '' : '/${HealthNumber.format(last.secondaryMilliunits!)}'}';
    return Material(color: Colors.transparent, child: InkWell(
      borderRadius: BorderRadius.circular(13), onTap: _busy ? null : () => _selectMetric(metric),
      child: AnimatedContainer(
        key: ValueKey('health-metric-${metric.name}'),
        duration: AppMotion.duration(context), curve: AppMotion.curve,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: selected ? AppPalette.tint(context) : AppPalette.card(context),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: selected ? AppPalette.brandInk(context) : AppPalette.border(context), width: .8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(_metricIcon(metric), size: 20, color: AppPalette.brandInk(context)),
            const SizedBox(width: 6),
            Expanded(child: Text(metric.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
            if (selected) Icon(Icons.check_circle, size: 14, color: AppPalette.brandInk(context)),
          ]),
          const SizedBox(height: 7),
          Text(value, textDirection: TextDirection.ltr, maxLines: 1,
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: AppPalette.ink(context, AppColors.ink))),
          Text(last == null ? 'هنوز ثبت نشده' : '${metric.unit} · ${persianDateLabel(last.observedAt)}',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, color: AppPalette.ink(context, AppColors.muted))),
        ]),
      ),
    ));
  }

  Widget _recordTile(HealthMeasurement record) {
    final metric = HealthMetric.fromCode(record.metric);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      leading: AppIconTile(_metricIcon(metric)),
      title: Text(_reading(record.metric, record.primaryMilliunits, record.secondaryMilliunits),
        style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text('${metric.label} · ${persianDateLabel(record.observedAt, showTime: true)}'
        '${record.note?.isNotEmpty == true ? '\n${record.note}' : ''}',
        maxLines: 3, overflow: TextOverflow.ellipsis),
      trailing: PopupMenuButton<String>(
        tooltip: 'گزینه‌های اندازه‌گیری', enabled: !_busy,
        onSelected: (action) {
          if (action == 'edit') _edit(record);
          if (action == 'history') _history(record);
          if (action == 'archive') _archive(record);
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('اصلاح ثبت')),
          PopupMenuItem(value: 'history', child: Text('تاریخچه اصلاحات')),
          PopupMenuItem(value: 'archive', child: Text('بایگانی')),
        ],
      ),
      onTap: _busy ? null : () => _edit(record),
    );
  }

  Widget _healthDashboard(BuildContext context) {
    final filtered = _recentCombined.where((record) {
      final label = HealthMetric.fromCode(record.metric).label;
      return (!_onlySelectedMetric || record.metric == _metric.name) &&
        '$label ${record.note ?? ''} ${_reading(record.metric, record.primaryMilliunits, record.secondaryMilliunits)}'
          .contains(PersianDate.displayDigits(_historyQuery.trim()));
    }).toList();
    return RefreshIndicator(onRefresh: _reload, child: ListView(
      key: const ValueKey('health-dashboard-scroll'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(15, 17, 15, 28), children: [
        Row(children: [
          Expanded(child: Text('سلامت', style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: AppPalette.ink(context, AppColors.ink), fontWeight: FontWeight.w900))),
          Icon(Icons.person_outline, color: AppPalette.brandInk(context), size: 19),
          const SizedBox(width: 5),
          Flexible(child: Text(PersianDate.displayDigits(widget.profile.displayName),
            overflow: TextOverflow.ellipsis, style: TextStyle(color: AppPalette.brandInk(context), fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 12),
        AppWaveBanner(child: Row(children: [
          const Icon(Icons.monitor_heart_outlined, color: Colors.white, size: 34),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('سلامت من', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
            Text('${_latest.length} از 4 شاخص دارای سابقه ثبت', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ])),
        ])),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _metricTile(HealthMetric.pressure)), const SizedBox(width: 9),
          Expanded(child: _metricTile(HealthMetric.weight)),
        ]),
        const SizedBox(height: 9),
        Row(children: [
          Expanded(child: _metricTile(HealthMetric.glucose)), const SizedBox(width: 9),
          Expanded(child: _metricTile(HealthMetric.pulse)),
        ]),
        const SizedBox(height: 12),
        AppGradientButton(label: 'ثبت ${_metric.label}', icon: Icons.add,
          onPressed: _busy ? null : () => _edit()),
        const SizedBox(height: 18),
        AppSectionHeading('روند ${_metric.label}', icon: Icons.show_chart),
        const SizedBox(height: 8),
        AppPanel(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            for (final days in [7, 30, 90])
              Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(label: Text('$days روز'), selected: _days == days,
                  onSelected: _busy ? null : (_) {
                    if (_days == days) return;
                    setState(() { _days = days; _records = []; }); _reload();
                  }))),
          ]),
          const SizedBox(height: 8),
          AnimatedSize(duration: AppMotion.duration(context), curve: AppMotion.curve,
            child: _loading ? const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
              : _error != null ? ListTile(title: Text(_error!),
                  trailing: IconButton(icon: const Icon(Icons.refresh), onPressed: _reload))
              : _records.isEmpty ? Padding(padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Column(children: [
                    Icon(_metricIcon(_metric), size: 36, color: AppPalette.brandInk(context)),
                    const SizedBox(height: 8),
                    Text('در $_days روز گذشته برای ${_metric.label} داده‌ای ثبت نشده است.', textAlign: TextAlign.center),
                  ]))
              : HealthChart(metric: _metric, records: _records)),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _busy ? null : () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => HealthReportScreen(
              profile: widget.profile, metric: _metric, repository: widget.repository, initialDays: _days))),
            icon: const Icon(Icons.assignment_outlined), label: const Text('نمودار و نمایش به پزشک')),
        ])),
        const SizedBox(height: 19),
        const AppSectionHeading('اندازه‌گیری‌های اخیر', icon: Icons.history),
        const SizedBox(height: 8),
        if (_recentCombined.isEmpty)
          const AppPanel(child: Text('پس از اولین ثبت، سوابق شما اینجا نمایش داده می‌شوند.'))
        else ...[
          TextField(onChanged: (v) => setState(() => _historyQuery = v),
            decoration: const InputDecoration(hintText: 'جست‌وجو در سوابق', prefixIcon: Icon(Icons.search))),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('فقط شاخص انتخاب‌شده'),
            value: _onlySelectedMetric, onChanged: (v) => setState(() => _onlySelectedMetric = v)),
          AppPanel(padding: EdgeInsets.zero, child: Column(children: [
            if (filtered.isEmpty) const Padding(padding: EdgeInsets.all(15), child: Text('نتیجه‌ای پیدا نشد.')),
            for (final (index, record) in filtered.take(5).indexed) ...[
              if (index > 0) Divider(height: 1, color: AppPalette.border(context)),
              _recordTile(record),
            ],
            if (filtered.length > 5)
              TextButton.icon(icon: const Icon(Icons.history), label: Text('همه سوابق (${filtered.length})'),
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('همه سوابق سلامت')),
                    body: ListView.builder(padding: const EdgeInsets.all(12), itemCount: filtered.length,
                      itemBuilder: (_, i) => Card(child: ListTile(
                        title: Text(_reading(filtered[i].metric, filtered[i].primaryMilliunits, filtered[i].secondaryMilliunits)),
                        subtitle: Text('${HealthMetric.fromCode(filtered[i].metric).label} · ${persianDateLabel(filtered[i].observedAt, showTime: true)}'),
                      ))))));
                }),
          ])),
        ],
        const SizedBox(height: 19),
        const AppSectionHeading('پیگیری‌های مراقبتی', icon: Icons.event_available_outlined),
        const SizedBox(height: 8),
        AppPanel(padding: EdgeInsets.zero, child: Column(children: [
          ListTile(leading: const AppIconTile(Icons.calendar_month_outlined),
            title: const Text('ویزیت‌ها و نوبت‌های پزشک'), subtitle: const Text('برنامه‌ریزی و چک‌لیست ویزیت'),
            trailing: const Icon(Icons.chevron_left),
            onTap: widget.onOpenCareSection == null ? widget.onOpenCareHub : () => widget.onOpenCareSection!(1)),
          Divider(height: 1, color: AppPalette.border(context)),
          ListTile(leading: const AppIconTile(Icons.fact_check_outlined),
            title: const Text('کارها و چک‌لیست ویزیت'), subtitle: const Text('پیگیری آزمایش و کارهای مراقبتی'),
            trailing: const Icon(Icons.chevron_left),
            onTap: widget.onOpenCareSection == null ? widget.onOpenCareHub : () => widget.onOpenCareSection!(0)),
        ])),
        const SizedBox(height: 12),
        Text('اندازه‌گیری‌ها توسط شما ثبت شده‌اند؛ این برنامه تشخیص پزشکی نمی‌دهد.',
          style: TextStyle(fontSize: 11, color: AppPalette.ink(context, AppColors.muted)), textAlign: TextAlign.center),
      ],
    ));
  }

}

class _HealthEntryForm extends StatefulWidget {
  const _HealthEntryForm({required this.initialMetric, this.original});

  final HealthMetric initialMetric;
  final HealthMeasurement? original;

  @override
  State<_HealthEntryForm> createState() => _HealthEntryFormState();
}

class _HealthEntryFormState extends State<_HealthEntryForm> {
  late HealthMetric _metric;
  late DateTime _observedAt;
  late String _glucoseContext;
  late final TextEditingController _first;
  late final TextEditingController _second;
  late final TextEditingController _note;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final original = widget.original;
    _metric = widget.initialMetric;
    _observedAt = original?.observedAt.toLocal() ?? DateTime.now();
    _glucoseContext = original?.context ?? 'other';
    _first = TextEditingController(
      text: original == null
          ? ''
          : HealthNumber.format(original.primaryMilliunits),
    );
    _second = TextEditingController(
      text: original?.secondaryMilliunits == null
          ? ''
          : HealthNumber.format(original!.secondaryMilliunits!),
    );
    _note = TextEditingController(text: original?.note ?? '');
  }

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showPersianDatePicker(
      context: context,
      initialDate: _observedAt,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      title: 'تاریخ اندازه‌گیری',
    );
    if (!mounted || date == null) return;
    setState(
      () => _observedAt = DateTime(
        date.year,
        date.month,
        date.day,
        _observedAt.hour,
        _observedAt.minute,
      ),
    );
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_observedAt),
    );
    if (!mounted || time == null) return;
    setState(
      () => _observedAt = DateTime(
        _observedAt.year,
        _observedAt.month,
        _observedAt.day,
        time.hour,
        time.minute,
      ),
    );
  }

  void _save() {
    try {
      final first = HealthNumber.parseMilliunits(_first.text);
      final second = _metric.hasSecondValue
          ? HealthNumber.parseMilliunits(_second.text)
          : null;
      final draft = HealthMeasurementDraft(
        metric: _metric,
        primaryMilliunits: first,
        secondaryMilliunits: second,
        observedAt: _observedAt,
        context: _metric == HealthMetric.glucose ? _glucoseContext : null,
        note: _note.text.trim(),
      );
      if (_observedAt.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
        throw FormatException('زمان اندازه‌گیری نباید در آینده باشد.');
      }
      if (draft.note!.length > 500) {
        throw FormatException('یادداشت حداکثر 500 نویسه است.');
      }
      Navigator.of(context).pop(draft);
    } catch (error) {
      setState(() => _validationError = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.surface(context, AppColors.background),
      appBar: AppBar(title: Text(widget.original == null ? 'ثبت اندازه‌گیری' : 'اصلاح اندازه‌گیری'),
        backgroundColor: AppPalette.surface(context, AppColors.primary), foregroundColor: Colors.white,
        titleTextStyle: AppTypography.onPrimaryAppBar),
      body: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeading(
            widget.original == null ? 'ثبت اندازه‌گیری' : 'اصلاح اندازه‌گیری',
            icon: Icons.monitor_heart_outlined,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppPalette.surface(context, AppColors.mint),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'نتیجه‌های اندازه‌گیری خودتان را ثبت کنید. این اطلاعات به معنای تأیید پزشکی نیست.',
              style: TextStyle(color: AppPalette.ink(context, AppColors.primaryDark), fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
          if (widget.original == null)
            AppChoiceField<HealthMetric>(
              value: _metric,
              label: 'نوع اندازه‌گیری',
              options: [
                for (final metric in HealthMetric.values)
                  AppChoiceOption(metric, metric.label),
              ],
              onChanged: (metric) {
                if (metric != null && metric != _metric) {
                  setState(() {
                    _metric = metric;
                    _first.clear();
                    _second.clear();
                    _validationError = null;
                  });
                }
              },
            )
          else
            Text('شاخص: ${_metric.label} (ثابت)'),
          const SizedBox(height: 8),
          TextField(
            controller: _first,
                inputFormatters: const [EnglishDigitsInputFormatter()],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.monitor_heart_outlined),
              labelText: _metric == HealthMetric.pressure
                  ? 'عدد بالایی فشار (mmHg)'
                  : '${_metric.label} (${_metric.unit})',
            ),
          ),
          if (_metric.hasSecondValue) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _second,
                inputFormatters: const [EnglishDigitsInputFormatter()],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.monitor_heart_outlined),
                labelText: 'عدد پایینی فشار (mmHg)',
              ),
            ),
          ],
          if (_metric == HealthMetric.glucose) ...[
            const SizedBox(height: 10),
            AppChoiceField<String>(
              value: _glucoseContext,
              label: 'شرایط اندازه‌گیری',
              options: const [
                AppChoiceOption('fasting', 'ناشتا'),
                AppChoiceOption('before_meal', 'قبل غذا'),
                AppChoiceOption('after_meal', 'بعد غذا'),
                AppChoiceOption('other', 'سایر شرایط'),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _glucoseContext = value);
              },
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: const Text('تاریخ اندازه‌گیری'),
              ),
              OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule),
                label: const Text('ساعت'),
              ),
            ],
          ),
          Text(
            'شمسی: ${persianDateLabel(_observedAt, showTime: true)}'
            ' · میلادی: ${healthDateTimeLabel(_observedAt)}',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLength: 500,
            maxLines: 2,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'یادداشت اختیاری',
            ),
          ),
          if (_validationError != null)
            Text(_validationError!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 8),
          Text(
            'اطلاعات ثبت‌شده توسط کاربر؛ تأیید پزشکی نشده.',
            style: TextStyle(color: AppPalette.ink(context, AppColors.muted), fontSize: 12),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('انصراف'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('ذخیره اندازه‌گیری'),
                ),
              ),
            ],
          ),
        ],
      ),
      ),
    );
  }
}
