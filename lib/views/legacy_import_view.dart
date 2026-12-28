// Not a port: the first launch after the update from the Capacitor (Vue)
// version moves its data (modules/legacy_import) behind this page. When that
// fails nothing was changed, so it can be tried again, or the user goes on
// without the old data (which stays on the device).
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../components/common/base/base_button.dart';
import '../components/general/loading_spinner.dart';
import '../theme/app_theme.dart';
import '../theme/poolato_colors.dart';
import '../theme/typography.dart';
import '../utilities/error_reporter.dart';

class LegacyImportApp extends StatelessWidget {
  const LegacyImportApp({super.key, required this.onImport, required this.onSkip, required this.onDone});

  final Future<void> Function() onImport;
  final Future<void> Function() onSkip;

  /// Imported or skipped: the app can start.
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final isDark = View.of(context).platformDispatcher.platformBrightness == Brightness.dark;
    return MaterialApp(
      title: 'Poolato',
      debugShowCheckedModeBanner: false,
      theme: buildPoolatoTheme(isDark: isDark, palette: 'spring'),
      locale: const Locale('fa', 'IR'),
      supportedLocales: const [Locale('fa', 'IR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: LegacyImportView(onImport: onImport, onSkip: onSkip, onDone: onDone),
    );
  }
}

class LegacyImportView extends StatefulWidget {
  const LegacyImportView({super.key, required this.onImport, required this.onSkip, required this.onDone});

  final Future<void> Function() onImport;
  final Future<void> Function() onSkip;
  final VoidCallback onDone;

  @override
  State<LegacyImportView> createState() => _LegacyImportViewState();
}

enum _Step { importing, failed, confirmingSkip }

class _LegacyImportViewState extends State<LegacyImportView> {
  _Step _step = _Step.importing;

  @override
  void initState() {
    super.initState();
    _import();
  }

  Future<void> _run(Future<void> Function() action, String where) async {
    if (_step != _Step.importing) setState(() => _step = _Step.importing);
    try {
      await action();
      if (mounted) widget.onDone();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': where});
      if (mounted) setState(() => _step = _Step.failed);
    }
  }

  Future<void> _import() => _run(widget.onImport, 'legacy import');
  Future<void> _skip() => _run(widget.onSkip, 'legacy import skip');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (title, text) = switch (_step) {
      _Step.importing => (
          'در حال انتقال اطلاعات به نسخه جدید',
          'لطفا تا پایان کار برنامه را نبندید.',
        ),
      _Step.failed => (
          'انتقال اطلاعات انجام نشد',
          'اطلاعات شما پاک نشده است. لطفا دوباره تلاش کنید؛ اگر باز هم انجام نشد، گوشی را یک بار خاموش و روشن کنید.',
        ),
      _Step.confirmingSkip => (
          'بدون اطلاعات قبلی ادامه می‌دهید؟',
          'برنامه خالی شروع می‌شود و انتقال خودکار دیگر انجام نمی‌شود. اگر همگام سازی یا فایل پشتیبان دارید، می‌توانید اطلاعات را از آن برگردانید.',
        ),
    };

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kMaxWidth),
            child: Padding(
              padding: EdgeInsets.all(space(6)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_step == _Step.importing) ...[
                    const Center(child: LoadingSpinner()),
                    SizedBox(height: space(6)),
                  ],
                  Text(title,
                      textAlign: TextAlign.center,
                      style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
                  SizedBox(height: space(3)),
                  Text(text,
                      textAlign: TextAlign.center,
                      style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant)),
                  if (_step == _Step.failed) ...[
                    SizedBox(height: space(8)),
                    BaseButton(
                      key: const ValueKey('legacy-import-retry'),
                      isBlock: true,
                      onPressed: _import,
                      child: const Text('تلاش دوباره'),
                    ),
                    SizedBox(height: space(3)),
                    BaseButton(
                      key: const ValueKey('legacy-import-skip'),
                      isBlock: true,
                      variant: ButtonVariant.outline,
                      onPressed: () => setState(() => _step = _Step.confirmingSkip),
                      child: const Text('ادامه بدون اطلاعات قبلی'),
                    ),
                  ],
                  if (_step == _Step.confirmingSkip) ...[
                    SizedBox(height: space(8)),
                    BaseButton(
                      key: const ValueKey('legacy-import-back'),
                      isBlock: true,
                      onPressed: () => setState(() => _step = _Step.failed),
                      child: const Text('بازگشت'),
                    ),
                    SizedBox(height: space(3)),
                    BaseButton(
                      key: const ValueKey('legacy-import-skip-confirm'),
                      isBlock: true,
                      variant: ButtonVariant.outline,
                      onPressed: _skip,
                      child: const Text('ادامه بدون اطلاعات قبلی'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
