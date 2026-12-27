// Port of views/tools/account/edit-profile.vue (1.25): name, last name, the
// locked phone, the birthdate (a date picker sheet) and the gender
// (زن / مرد / بیخیال = ''). Edited in a draft; "ذخیره تغییرات" (enabled
// while it differs) saves it to the store, which sends it on the next sync,
// and goes back to the account page.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/date_picker.dart';
import '../../../constants/jalaali_data.dart';
import '../../../plugins/toast/toast.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import 'account_avatar.dart';
import 'account_input.dart';

// '' is the server's default: the user hasn't said
const List<({String value, String name})> kProfileGenders = [
  (value: 'female', name: 'زن'),
  (value: 'male', name: 'مرد'),
  (value: '', name: 'بیخیال'),
];

const List<String> _profileKeys = ['firstName', 'lastName', 'gender', 'birthdate'];

/// `${day} ${JALAALI_MONTH_NAMES[month - 1]} ${year}`, or 'انتخاب نشده'.
String birthdateText(String? birthdate) {
  if (birthdate == null || birthdate.isEmpty) return 'انتخاب نشده';
  final parts = birthdate.split('/').map(int.parse).toList();
  return '${parts[2]} ${JALAALI_MONTH_NAMES[parts[1] - 1]} ${parts[0]}';
}

class EditProfileView extends ConsumerStatefulWidget {
  const EditProfileView({super.key});

  @override
  ConsumerState<EditProfileView> createState() => _EditProfileViewState();
}

class _EditProfileViewState extends ConsumerState<EditProfileView> {
  // edited here, saved to the store only with the button
  late Map<String, dynamic> _draft = {
    'firstName': '',
    'lastName': '',
    'gender': '',
    'birthdate': '',
    ...ref.read(userProvider).profile,
  };
  late final TextEditingController _firstName = TextEditingController(text: '${_draft['firstName'] ?? ''}');
  late final TextEditingController _lastName = TextEditingController(text: '${_draft['lastName'] ?? ''}');

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    super.dispose();
  }

  void _set(String key, Object? value) => setState(() => _draft = {..._draft, key: value});

  String get _gender => '${_draft['gender'] ?? ''}';

  // JS `(x || '')`
  static String _orEmpty(Object? v) => (v == null || v == '') ? '' : '$v';

  bool _isChanged(Map<String, dynamic> profile) =>
      _profileKeys.any((key) => _orEmpty(_draft[key]) != _orEmpty(profile[key]));

  // an empty birthdate opens the picker on today
  Future<void> _pickBirthdate() async {
    final p = context.palette;
    final birthdate = _orEmpty(_draft['birthdate']);
    final picked = await showPoolatoSheet<String>(
      context,
      mutedHandle: true,
      backgroundColor: p.surfaceContainer,
      builder: (sheetContext) => DatePicker(
        title: 'تاریخ تولد',
        value: birthdate.isEmpty ? null : birthdate,
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null) _set('birthdate', picked);
  }

  void _save() {
    ref.read(userProvider.notifier).setProfileData({
      ..._draft,
      'firstName': _orEmpty(_draft['firstName']).trim(),
      'lastName': _orEmpty(_draft['lastName']).trim(),
    });
    toast.success('پروفایل ذخیره شد.');
    // router.replace({ name: 'account' }): back to the page that opened it
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(RouteNames.account);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final user = ref.watch(userProvider);
    final changed = _isChanged(user.profile);

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          const BaseReturnHeader(title: 'ویرایش پروفایل', returnPath: '/tools/account'),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                  child: CustomScrollView(
                    slivers: [
                      // flex: 1 0 auto, the button at the bottom (margin-top: auto)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(8)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: EdgeInsets.only(bottom: space(1)),
                                child: Center(
                                  child: AccountAvatar(
                                    firstName: _orEmpty(_draft['firstName']),
                                    lastName: _orEmpty(_draft['lastName']),
                                    size: 88,
                                  ),
                                ),
                              ),
                              SizedBox(height: space(4)),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: AccountField(
                                      label: 'نام',
                                      child: AccountInput(
                                        fieldKey: const ValueKey('edit-profile-first-name'),
                                        controller: _firstName,
                                        autofillHints: const [AutofillHints.givenName],
                                        onChanged: (v) => _set('firstName', v),
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: space(3)),
                                  Expanded(
                                    child: AccountField(
                                      label: 'نام خانوادگی',
                                      child: AccountInput(
                                        fieldKey: const ValueKey('edit-profile-last-name'),
                                        controller: _lastName,
                                        autofillHints: const [AutofillHints.familyName],
                                        onChanged: (v) => _set('lastName', v),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: space(4)),
                              AccountField(
                                label: 'شماره همراه',
                                child: AccountInput(
                                  locked: true,
                                  prepend: BaseIcon('lock', size: 16, color: p.onSurfaceVariant),
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Text(
                                      user.isLoggedIn ? (user.get<String>('phone') ?? '') : 'وارد حساب کاربری نشده‌اید',
                                      textDirection: user.isLoggedIn ? TextDirection.ltr : null,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: space(4)),
                              AccountField(
                                label: 'تاریخ تولد',
                                child: GestureDetector(
                                  key: const ValueKey('edit-profile-birthdate'),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _pickBirthdate,
                                  child: AccountInput(
                                    prepend: BaseIcon('calendar.outline', size: 20, color: p.onSurface),
                                    append: BaseIcon('alt-arrow-down.outline', size: 20, color: p.onSurface),
                                    child: Align(
                                      alignment: AlignmentDirectional.centerStart,
                                      child: Text(birthdateText(_orEmpty(_draft['birthdate']))),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: space(4)),
                              AccountField(label: 'جنسیت', child: _genders(p)),
                              SizedBox(height: space(4)),
                              const Spacer(),
                              BaseButton(
                                key: const ValueKey('edit-profile-save'),
                                isBlock: true,
                                disabled: !changed,
                                onPressed: _save,
                                child: const Text('ذخیره تغییرات'),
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
          ),
        ],
      ),
    );
  }

  Widget _genders(PoolatoColors p) {
    return Semantics(
      label: 'جنسیت',
      child: Container(
        height: 44,
        padding: EdgeInsets.all(space(1)),
        decoration: BoxDecoration(color: p.surfaceContainerHigh, borderRadius: BorderRadius.circular(space(3))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < kProfileGenders.length; i++) ...[
              if (i > 0) SizedBox(width: space(1)),
              Expanded(child: _genderOption(p, kProfileGenders[i])),
            ],
          ],
        ),
      ),
    );
  }

  Widget _genderOption(PoolatoColors p, ({String value, String name}) option) {
    final active = _gender == option.value;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: active,
      button: true,
      child: GestureDetector(
        key: ValueKey('edit-profile-gender-${option.value}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _set('gender', option.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? p.surfaceContainer : const Color(0x00000000),
            borderRadius: BorderRadius.circular(9),
            boxShadow: active ? const [BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 2)] : null,
          ),
          child: Text(
            option.name,
            style: TextStyle(
              fontFamily: kFontFamily,
              fontSize: 13,
              height: 20 / 13,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? p.onSurface : p.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
