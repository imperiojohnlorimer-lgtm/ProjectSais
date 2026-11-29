import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../models/app_state.dart';
import '../../models/models.dart';
import '../../theme/app_snackbar.dart';
import '../../theme/app_theme.dart';
import '../../utils/input_formats.dart';
import '../../utils/philippine_dates.dart';
import '../../widgets/application_form_actions.dart';
import '../../widgets/avatar_editor.dart';
import '../../widgets/shared_widgets.dart';
import '../../widgets/profile_widgets.dart';
import '../../tour/take_tour_button.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isEditing = false;
  bool _isUploadingPhoto = false;

  /// A skill is being saved: the boxes wait, so two quick taps can't race.
  /// Kept here, not in the skills section, which a rebuild recreates.
  bool _savingSkills = false;
  late TextEditingController _firstNameCtrl;
  late TextEditingController _middleNameCtrl;
  late TextEditingController _lastNameCtrl;
  // Empty for none.
  String _suffix = '';
  late TextEditingController _phoneCtrl;
  late TextEditingController _addressCtrl;
  bool _hasInitializedControllers = false;

  @override
  void initState() {
    super.initState();
    _firstNameCtrl = TextEditingController();
    _middleNameCtrl = TextEditingController();
    _lastNameCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();
    _addressCtrl = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasInitializedControllers) {
      final user = context.watch<AppState>().currentUser;
      if (user != null) {
        _fillFrom(user);
        _hasInitializedControllers = true;
      }
    }
  }

  /// Puts [user]'s saved details in the fields.
  void _fillFrom(User user) {
    // A name saved before names were split starts from a guess.
    final name = user.nameParts;
    _firstNameCtrl.text = name.first;
    _middleNameCtrl.text = name.middle;
    _lastNameCtrl.text = name.last;
    _suffix = name.suffix;
    _phoneCtrl.text = user.phone ?? '';
    _addressCtrl.text = user.address ?? '';
  }

  /// True while linking a Google account (one popup at a time).
  bool _linkingGoogle = false;

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _middleNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  /// Picks an image, lets the user frame it, then stores the crop.
  ///
  /// There is no "are you sure" step before the picker any more: the editor
  /// is itself the confirmation, and the old sheet just added a tap.
  Future<void> _pickProfileImage() async {
    final appState = context.read<AppState>();
    final messenger = ScaffoldMessenger.maybeOf(context);

    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (!mounted || picked == null) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      final cropped = await showAvatarEditor(context, bytes);
      if (!mounted || cropped == null) return;

      // Saving goes to the server, so show it on the avatar rather than
      // leaving the card looking untouched until the snackbar lands.
      setState(() => _isUploadingPhoto = true);
      try {
        await appState.updateProfile(
          avatar: 'data:image/png;base64,${base64Encode(cropped)}',
        );
      } finally {
        if (mounted) setState(() => _isUploadingPhoto = false);
      }
      if (!mounted) return;

      messenger?.showSnackBar(
        const SnackBar(
          content: Text('Profile picture updated.'),
          backgroundColor: AppTheme.emerald500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
          margin: EdgeInsets.all(16),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Could not update profile picture: $e'),
          backgroundColor: AppTheme.red500,
          behavior: SnackBarBehavior.floating,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  /// Only an Admin may rename an account, their own included: payroll and
  /// several screens match records to people by name, so the Firestore
  /// rules refuse a self-chosen name from anyone else.
  bool _canEditName(AppState state) => state.role == 'Admin';

  void _showProblem(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.red500,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Future<void> _toggleEditing() async {
    if (_isEditing) {
      final state = context.read<AppState>();
      final name = PersonName(
        first: _firstNameCtrl.text,
        middle: _middleNameCtrl.text,
        last: _lastNameCtrl.text,
        suffix: _suffix,
      );
      if (_canEditName(state) && !name.isComplete) {
        _showProblem('Enter your first and last name.');
        return;
      }
      final phone = _phoneCtrl.text.trim();
      if (phone.isNotEmpty && !isValidPhoneNumber(phone)) {
        _showProblem('Enter a valid phone number, e.g. 09XX XXX XXXX.');
        return;
      }
      try {
        await runWithBusy(
          context,
          () => state.updateProfile(
            nameParts: _canEditName(state) ? name : null,
            phone: _phoneCtrl.text.trim(),
            address: _addressCtrl.text.trim(),
            yearLevel: state.currentUser?.yearLevel,
          ),
          message: 'Saving…',
        );
      } catch (e) {
        if (mounted) _showProblem('Could not save your profile: $e');
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Profile updated.'),
          backgroundColor: AppTheme.emerald500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    } else {
      // Editing starts from what is saved now (it may have changed since
      // the page opened), so saving can't put back an old phone or address.
      final user = context.read<AppState>().currentUser;
      if (user != null) _fillFrom(user);
    }
    setState(() => _isEditing = !_isEditing);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final user = state.currentUser;
    final isMobile = MediaQuery.sizeOf(context).width < 900;
    final saApplication = user?.role == 'Student Assistant'
        ? (state.myCurrentApplication ??
              state.myArchivedApplications.firstOrNull)
        : null;
    final hasApplicationForm =
        saApplication != null &&
        (saApplication.applicationFormDoc != null ||
            saApplication.applicationForm != null);

    if (user == null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isMobile ? 20 : 32,
            vertical: isMobile ? 40 : 80,
          ),
          child: Text(
            'Loading profile... please wait.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: isMobile ? 16 : 18,
              color: AppTheme.slate600,
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 16 : 32,
        vertical: isMobile ? 20 : 28,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProfilePageHeading(
            title: "${user.name}'s Profile",
            subtitle: 'Manage your personal information and account settings',
            isMobile: isMobile,
          ),
          SizedBox(height: isMobile ? 20 : 28),

          if (isMobile)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _identityCard(user, state),
                const SizedBox(height: 20),
                _detailsCard(user, state),
                if (hasApplicationForm) ...[
                  const SizedBox(height: 20),
                  _applicationFormCard(saApplication),
                ],
                const SizedBox(height: 20),
                _accountCard(user, state),
              ],
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 280,
                  child: Column(
                    children: [
                      _identityCard(user, state),
                      const SizedBox(height: 20),
                      _accountCard(user, state),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _detailsCard(user, state),
                      if (hasApplicationForm) ...[
                        const SizedBox(height: 20),
                        _applicationFormCard(saApplication),
                      ],
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _identityCard(User user, AppState state) {
    return ProfileIdentityCard(
      avatarUrl: user.avatar,
      initials: user.initials,
      name: user.name,
      role: state.role,
      onEditPhoto: _pickProfileImage,
      isUploadingPhoto: _isUploadingPhoto,
      contacts: [
        ProfileContact(Icons.email_outlined, user.email),
        ProfileContact(
          Icons.phone_outlined,
          (user.phone?.isEmpty ?? true) ? '—' : user.phone!,
        ),
        ProfileContact(
          Icons.location_on_outlined,
          (user.address?.isEmpty ?? true) ? '—' : user.address!,
        ),
      ],
    );
  }

  Widget _detailsCard(User user, AppState state) {
    return ProfileCard(
      icon: Icons.badge_outlined,
      title: 'Personal Information',
      trailing: ProfileEditButton(
        isEditing: _isEditing,
        onPressed: _toggleEditing,
      ),
      child: _isEditing
          ? _editingFields(canEditName: _canEditName(state))
          : _viewFields(user, state),
    );
  }

  Widget _viewFields(User user, AppState state) {
    final offices = state.currentUserOffices.map((o) => o.name).join(', ');
    String orDash(String? value) =>
        (value == null || value.isEmpty) ? '—' : value;
    // The Admin, a Head and a Supervisor have no Student ID, SA ID, program
    // or year level, and the Admin and Head no office: those rows are only
    // for students and the Student Assistants who share this page.
    final isStudentRole = user.role == 'Student Assistant';
    final hasOffice = user.role == 'Supervisor' || isStudentRole;

    return ProfileFieldGrid(
      fields: [
        ProfileFieldData('Full name', user.name, Icons.person_outline),
        ProfileFieldData('Email address', user.email, Icons.email_outlined),
        ProfileFieldData(
          'Department',
          orDash(user.department),
          Icons.business_outlined,
        ),
        if (hasOffice)
          ProfileFieldData(
            'Office',
            offices.isEmpty ? 'Unassigned' : offices,
            Icons.business_center_outlined,
          ),
        ProfileFieldData(
          'Phone number',
          orDash(user.phone),
          Icons.phone_outlined,
        ),
        ProfileFieldData(
          'Campus',
          orDash(user.campus),
          Icons.location_city_outlined,
        ),
        if (isStudentRole) ...[
          ProfileFieldData(
            'Student ID',
            // Checked by the Head against the school ID when approved.
            user.isStudentIdVerified
                ? '${user.studentId} · Verified'
                : orDash(user.studentId),
            Icons.badge_outlined,
          ),
          ProfileFieldData(
            'Course/Program',
            orDash(user.courseProgram),
            Icons.school_outlined,
          ),
          ProfileFieldData(
            'Year level',
            orDash(user.yearLevel),
            Icons.timeline_outlined,
          ),
        ],
        ProfileFieldData(
          'Home address',
          orDash(user.address),
          Icons.location_on_outlined,
        ),
        if (isStudentRole)
          ProfileFieldData('SA ID', orDash(user.saId), Icons.badge_outlined),
        if (user.role == 'Student Assistant')
          ProfileFieldData(
            'Student Assistant since',
            philippineDayText(user.acceptedAt) ?? 'Not recorded',
            Icons.event_available_outlined,
          ),
      ],
    );
  }

  Widget _editingFields({required bool canEditName}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canEditName) ...[
          _nameField('First name', _firstNameCtrl),
          const SizedBox(height: 16),
          _nameField('Middle name', _middleNameCtrl),
          const SizedBox(height: 16),
          _nameField('Last name', _lastNameCtrl),
          const SizedBox(height: 16),
          ProfileDropdownField(
            label: 'Suffix',
            value: _suffix,
            options: const ['', ...PersonName.suffixes],
            labelOf: (s) => s.isEmpty ? 'None' : s,
            onChanged: (s) => setState(() => _suffix = s),
            icon: Icons.person_add_alt_outlined,
          ),
          const SizedBox(height: 16),
        ] else ...[
          const Text(
            'To change your name, ask an administrator.',
            style: TextStyle(fontSize: 13, color: AppTheme.slate600),
          ),
          const SizedBox(height: 16),
        ],
        ProfileTextField(
          label: 'Phone number',
          controller: _phoneCtrl,
          icon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
          inputFormatters: [PhoneNumberFormatter()],
        ),
        const SizedBox(height: 16),
        ProfileTextField(
          label: 'Home address',
          controller: _addressCtrl,
          icon: Icons.location_on_outlined,
        ),
      ],
    );
  }

  Widget _nameField(String label, TextEditingController controller) =>
      ProfileTextField(
        label: label,
        controller: controller,
        icon: Icons.person_outline,
        textCapitalization: TextCapitalization.words,
        inputFormatters: [nameFormatter],
      );

  Widget _applicationFormCard(Application application) {
    return ProfileCard(
      icon: Icons.assignment_outlined,
      title: 'My Application Form',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Download or view a copy of your filled Application Form for '
            'Student Assistantship.',
            style: TextStyle(fontSize: 12.5, color: AppTheme.slate600),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () =>
                    previewFilledApplicationForm(context, application),
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: const Text('Preview Form'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.maroon,
                  side: const BorderSide(color: AppTheme.maroon200),
                ),
              ),
              AsyncButton(
                kind: AsyncButtonKind.elevated,
                onPressed: () =>
                    downloadFilledApplicationForm(context, application),
                icon: Icons.download_rounded,
                label: 'Download (.docx)',
                busyLabel: 'Downloading…',
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.maroon,
                  foregroundColor: Colors.white,
                  elevation: 0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Skills and the Google link are about the account rather than the person,
  /// so they sit in their own card instead of trailing the details.
  Widget _accountCard(User user, AppState state) {
    return ProfileCard(
      icon: Icons.manage_accounts_outlined,
      title: 'Account',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _skillsSection(
            user,
            state,
            canEditSkills: state.role == 'Head' || state.role == 'Supervisor',
          ),
          const SizedBox(height: 12),
          _googleAccountButton(state),
          const SizedBox(height: 8),
          const TakeTourButton(),
        ],
      ),
    );
  }

  Widget _skillsSection(
    User user,
    AppState state, {
    required bool canEditSkills,
  }) {
    final selectedSkills = {...state.skillsForUser(user)};
    final availableSkills = {...state.skills, ...selectedSkills}.toList()
      ..sort();

    return StatefulBuilder(
      builder: (context, setState) => Theme(
        // Drops the ExpansionTile's default divider lines, which cut right
        // across the card.
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 4),
          leading: const Icon(Icons.stars_outlined, color: AppTheme.maroon),
          title: const Text(
            'Skills & Qualifications',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '${selectedSkills.length} selected',
            style: const TextStyle(fontSize: 12, color: AppTheme.slate500),
          ),
          children: availableSkills.isEmpty
              ? [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'No saved skills available.',
                      style: TextStyle(color: AppTheme.slate500),
                    ),
                  ),
                ]
              : availableSkills
                    .map(
                      (skill) => CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        activeColor: AppTheme.maroon,
                        title: Text(
                          skill,
                          style: const TextStyle(fontSize: 13),
                        ),
                        value: selectedSkills.contains(skill),
                        onChanged: !canEditSkills || _savingSkills
                            ? null
                            : (checked) async {
                                if (_savingSkills) return;
                                final before = selectedSkills.toList();
                                setState(() {
                                  _savingSkills = true;
                                  if (checked == true) {
                                    selectedSkills.add(skill);
                                  } else {
                                    selectedSkills.remove(skill);
                                  }
                                });
                                try {
                                  await state.updateProfile(
                                    skills: selectedSkills.toList(),
                                  );
                                } catch (e) {
                                  // Not saved: put the box back.
                                  selectedSkills
                                    ..clear()
                                    ..addAll(before);
                                  if (context.mounted) {
                                    AppSnackBar.error(
                                      context,
                                      'Could not save your skills: $e',
                                    );
                                  }
                                } finally {
                                  _savingSkills = false;
                                  if (context.mounted) setState(() {});
                                }
                              },
                      ),
                    )
                    .toList(),
        ),
      ),
    );
  }

  Widget _googleAccountButton(AppState state) {
    final linked = state.isGoogleAccountLinked;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: linked || _linkingGoogle
            ? null
            : () async {
                setState(() => _linkingGoogle = true);
                final String? error;
                try {
                  error = await state.linkGoogleAccount();
                } finally {
                  if (mounted) setState(() => _linkingGoogle = false);
                }
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      error ?? 'Google account linked successfully.',
                    ),
                    backgroundColor: error == null
                        ? AppTheme.emerald500
                        : AppTheme.red500,
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    margin: const EdgeInsets.all(16),
                  ),
                );
              },
        icon: Icon(linked ? Icons.check_circle_outline : Icons.link, size: 17),
        label: Text(linked ? 'Google account linked' : 'Link Google account'),
      ),
    );
  }
}
