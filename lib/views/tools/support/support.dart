// Port of views/tools/support/support.vue: the support channels and a message
// form. The Telegram/VPN modal isn't ported: nothing opens it in the Vue file.
//
// Different on purpose: Vue opened the app link and, 1.2s later, always the
// web page too (its `clicked` never turns true). Here the web page only opens
// when there is no app for the link.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_text_input.dart';
import '../../../plugins/vee_validate/rules.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

typedef SupportWay = ({String heading, String details, String icon, String appUrl, String webUrl});

const List<SupportWay> supportWays = [
  (
    heading: 'ارسال پیام به پشتیبانی از طریق کانال پولاتو در تلگرام',
    details: 'قبل از شروع، از اتصال vpn خودتون مطمئن باشید.',
    icon: 'telegram',
    appUrl: 'tg://resolve?domain=poolato_wallet',
    webUrl: 'https://t.me/poolato_wallet',
  ),
  (
    heading: 'ارسال پیام به پشتیبانی از طریق کانال پولاتو در بله',
    details: 'آدرس کانال poolato_wallet می‌باشد.',
    icon: 'bale',
    appUrl: 'bale://join?domain=poolato_wallet',
    webUrl: 'https://ble.ir/poolato_wallet',
  ),
  (
    heading: 'ارسال پیام به پشتیبانی از طریق ایمیل',
    details: 'آدرس ایمیل پولاتو poolato.co@gmail.com می‌باشد.',
    icon: 'gmail',
    appUrl: 'mailto:poolato.co@gmail.com',
    webUrl: 'mailto:poolato.co@gmail.com',
  ),
];

Future<bool> _launch(String url) async {
  try {
    return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    return false; // no app for it
  }
}

class SupportView extends ConsumerStatefulWidget {
  const SupportView({super.key});

  @override
  ConsumerState<SupportView> createState() => _SupportViewState();
}

class _SupportViewState extends ConsumerState<SupportView> {
  String _email = '';
  final _message = TextEditingController();
  bool _showErrors = false;
  bool _isLoading = false;

  String? get _emailError => validate(_email, 'required|email', 'ایمیل');
  String? get _messageError => validate(_message.text, 'required', 'متن پیام');

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _openSupport(SupportWay support) async {
    if (await _launch(support.appUrl)) return;
    if (support.webUrl != support.appUrl) await _launch(support.webUrl);
  }

  Future<void> _onSubmit() async {
    if (_emailError != null || _messageError != null) {
      setState(() => _showErrors = true);
      return;
    }
    setState(() => _isLoading = true);
    try {
      await ref.read(userProvider.notifier).sendTicket({'email': _email, 'message': _message.text});
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const BaseReturnHeader(title: 'ارتباط با ما و پشتیبانی ', returnPath: '/tools'),
        Expanded(
          child: ListView(
            padding: EdgeInsets.all(space(4)),
            children: [
              for (final support in supportWays)
                Padding(
                  padding: EdgeInsets.only(bottom: space(5)),
                  child: GestureDetector(
                    key: ValueKey('support-${support.icon}'),
                    onTap: () => _openSupport(support),
                    child: Container(
                      padding: EdgeInsets.all(space(4)),
                      decoration: _card(),
                      child: _heading(support.icon, support.heading, support.details),
                    ),
                  ),
                ),
              _form(),
            ],
          ),
        ),
      ],
    );
  }

  BoxDecoration _card() {
    final p = context.palette;
    return BoxDecoration(
      color: p.surfaceContainer,
      borderRadius: BorderRadius.circular(space(4)),
      boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
    );
  }

  Widget _heading(String icon, String heading, String details) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: space(2),
      children: [
        Container(
          width: 60,
          height: 60,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.background, borderRadius: BorderRadius.circular(space(4))),
          child: BaseIcon(icon, size: 32, color: const Color(0xFFFAFAFA)),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: space(0.5),
            children: [
              Text(heading, style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
              Text(details, style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _form() {
    final p = context.palette;
    final text = PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10);
    return Container(
      padding: EdgeInsets.all(space(4)),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: space(4),
        children: [
          _heading(
            'support',
            'ارسال مستقیم انتقاد یا پیشنهاد',
            'پیشنهاد یا انتقاد شما باعث میشه که بتونیم خدمات بهتری بهتون ارائه کنیم.',
          ),
          _formGroup(
            error: _emailError,
            child: Padding(
              padding: EdgeInsets.all(space(4)),
              child: BaseTextInput(
                key: const ValueKey('support-email'),
                value: _email,
                onChanged: (value) => setState(() => _email = value),
                placeholder: 'ایمیل',
                keyboardType: TextInputType.emailAddress,
              ),
            ),
          ),
          _formGroup(
            error: _messageError,
            // rows="10", up to 300px, then it scrolls
            child: TextField(
              key: const ValueKey('support-message'),
              controller: _message,
              onChanged: (_) => setState(() {}),
              minLines: 10,
              maxLines: 13,
              style: text,
              cursorColor: p.primary,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.all(space(4)),
                hintText: 'متن پیام',
                hintStyle: text.copyWith(color: p['input-placeholder']),
              ),
            ),
          ),
          BaseButton(
            key: const ValueKey('support-submit'),
            isBlock: true,
            isLoading: _isLoading,
            size: ButtonSize.small,
            onPressed: _onSubmit,
            child: const Text('ارسال'),
          ),
        ],
      ),
    );
  }

  /// A bordered field with its error on the bottom border.
  Widget _formGroup({required String? error, required Widget child}) {
    final p = context.palette;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: p.border10),
            borderRadius: BorderRadius.circular(space(4)),
          ),
          child: child,
        ),
        if (_showErrors && error != null)
          Positioned(
            bottom: -8,
            right: space(4),
            child: Container(
              color: p.surfaceContainer,
              padding: EdgeInsets.symmetric(horizontal: space(1)),
              child: Text(error, style: PoolatoTypography.bodySmall.copyWith(color: p.error)),
            ),
          ),
      ],
    );
  }
}
