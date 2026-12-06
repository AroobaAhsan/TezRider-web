import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/profile_media_service.dart';
import '../../services/verification_service.dart';

const _green = Color(0xFF1B5E20);

class PickedImage {
  final Uint8List bytes;
  final String name;
  const PickedImage(this.bytes, this.name);
}

Future<PickedImage?> pickImageWithPreview(
  BuildContext context, {
  required String title,
  int maxBytes = ProfileMediaService.maxAvatarBytes,
  bool allowRemove = false,
  VoidCallback? onRemove,
}) async {
  final source = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
          if (!kIsWeb)
            Material(
              color: Colors.transparent,
              child: ListTile(
                leading: const Icon(Icons.photo_camera_rounded),
                title: Text('Take a photo'.tr),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
            ),
          Material(
            color: Colors.transparent,
            child: ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: Text('Choose from gallery'.tr),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ),
          if (allowRemove)
            Material(
              color: Colors.transparent,
              child: ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.red,
                ),
                title: Text(
                  'Remove picture'.tr,
                  style: TextStyle(color: Colors.red),
                ),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
            ),
        ],
      ),
    ),
  );
  if (source == 'remove') {
    onRemove?.call();
    return null;
  }
  if (source is! ImageSource) return null;

  XFile? file;
  try {
    file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 85,
    );
  } catch (e) {
    if (context.mounted) {
      _snack(
        context,
        source == ImageSource.camera
            ? 'Camera is not available. Allow camera permission or choose from gallery.'
            : 'Could not open the gallery. Allow photo permission and try again.',
      );
    }
    return null;
  }
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final invalid = ProfileMediaService.validateImage(
    bytes,
    file.name,
    maxBytes: maxBytes,
  );
  if (invalid != null) {
    if (context.mounted) _snack(context, invalid);
    return null;
  }
  if (!context.mounted) return null;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Preview'.tr),
      content: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: Image.memory(bytes, fit: BoxFit.contain),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Choose again'.tr),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: _green),
          child: Text('Use this picture'.tr),
        ),
      ],
    ),
  );
  return confirmed == true ? PickedImage(bytes, file.name) : null;
}

void _snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

class ProfileAvatarPicker extends StatefulWidget {
  final String? imageUrl;
  final String displayName;
  final double size;
  final bool required;

  final Future<String?> Function(PickedImage image) onUpload;

  final Future<String?> Function()? onRemove;

  const ProfileAvatarPicker({
    super.key,
    required this.imageUrl,
    required this.displayName,
    required this.onUpload,
    this.onRemove,
    this.size = 96,
    this.required = false,
  });

  @override
  State<ProfileAvatarPicker> createState() => _ProfileAvatarPickerState();
}

class _ProfileAvatarPickerState extends State<ProfileAvatarPicker> {
  bool _busy = false;

  String get _initials {
    final parts = widget.displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ''))
        .toUpperCase();
  }

  Future<void> _edit() async {
    final hasPhoto = (widget.imageUrl ?? '').isNotEmpty;
    final picked = await pickImageWithPreview(
      context,
      title: hasPhoto ? 'Change profile picture' : 'Add profile picture',
      allowRemove: hasPhoto && widget.onRemove != null,
      onRemove: () =>
          _run(() => widget.onRemove!(), 'Profile picture removed.'),
    );
    if (picked == null) return;
    await _run(() => widget.onUpload(picked), 'Profile picture updated.');
  }

  Future<void> _run(Future<String?> Function() action, String okMessage) async {
    setState(() => _busy = true);
    final error = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(context, error ?? okMessage);
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.imageUrl ?? '';
    final s = widget.size;
    return Semantics(
      button: true,
      label: url.isEmpty ? 'Add profile picture' : 'Change profile picture',
      child: GestureDetector(
        onTap: _busy ? null : _edit,
        child: SizedBox(
          width: s,
          height: s,
          child: Stack(
            children: [
              Positioned.fill(
                child: ClipOval(
                  child: url.isNotEmpty
                      ? Image.network(
                          url,
                          width: s,
                          height: s,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(Icons.person_rounded, color: Colors.grey),
                        )
                      : Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF1B5E20), Color(0xFF388E3C)],
                              begin: AlignmentDirectional.topStart,
                              end: AlignmentDirectional.bottomEnd,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            _initials,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: s * 0.36,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                ),
              ),
              if (_busy)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Uploading…'.tr,
                          style: TextStyle(color: Colors.white, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ),
              PositionedDirectional(
                end: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _green,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: Icon(
                    url.isEmpty
                        ? Icons.add_a_photo_rounded
                        : Icons.edit_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
              if (widget.required && url.isEmpty)
                PositionedDirectional(
                  start: 0,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red.shade600,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Required'.tr,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileCompletionCard extends StatelessWidget {
  final List<ProfileChecklistItem> items;
  final String title;
  final Color cardColor;
  final Color textColor;
  final Color subTextColor;

  const ProfileCompletionCard({
    super.key,
    required this.items,
    this.title = 'Profile completion',
    this.cardColor = Colors.white,
    this.textColor = const Color(0xFF1A1340),
    this.subTextColor = const Color(0xFF6B6B8A),
  });

  @override
  Widget build(BuildContext context) {
    final pct = VerificationService.completion(items);
    final done = VerificationService.allRequiredDone(items);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: (done ? _green : Colors.orange).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: textColor,
                  ),
                ),
              ),
              Text(
                '${(pct * 100).round()}%',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: done ? _green : Colors.orange.shade800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 8,
              backgroundColor: Colors.grey.shade200,
              color: done ? _green : Colors.orange,
              semanticsLabel: 'Profile ${(pct * 100).round()} percent complete',
            ),
          ),
          const SizedBox(height: 10),
          for (final i in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(
                    i.done
                        ? Icons.check_circle_rounded
                        : (i.required
                              ? Icons.error_outline_rounded
                              : Icons.radio_button_unchecked),
                    size: 18,
                    color: i.done
                        ? _green
                        : (i.required ? Colors.orange.shade800 : subTextColor),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      i.label,
                      style: TextStyle(fontSize: 13, color: textColor),
                    ),
                  ),
                  Text(
                    i.done
                        ? 'Completed'
                        : (i.required ? 'Required' : 'Optional'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: i.done
                          ? _green
                          : (i.required
                                ? Colors.orange.shade800
                                : subTextColor),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class VerificationStatusBadge extends StatelessWidget {
  final AccountVerificationStatus status;
  final bool onDark;
  const VerificationStatusBadge({
    super.key,
    required this.status,
    this.onDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = status.color;
    return Semantics(
      label: status.label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: onDark ? Colors.white : c.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(status.icon, size: 14, color: c),
            const SizedBox(width: 4),
            Text(
              status.label,
              style: TextStyle(
                color: c,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DocumentImageTile extends StatelessWidget {
  final String label;
  final bool required;
  final String? storedPath;
  final PickedImage? pending;
  final VoidCallback onPick;

  const DocumentImageTile({
    super.key,
    required this.label,
    required this.onPick,
    this.required = true,
    this.storedPath,
    this.pending,
  });

  @override
  Widget build(BuildContext context) {
    final has = pending != null || (storedPath ?? '').isNotEmpty;
    Widget preview;
    if (pending != null) {
      preview = Image.memory(pending!.bytes, fit: BoxFit.cover);
    } else if ((storedPath ?? '').isNotEmpty) {
      preview = FutureBuilder<String?>(
        future: ProfileMediaService.signedDocumentUrl(storedPath),
        builder: (_, snap) => snap.data == null
            ? const Center(child: Icon(Icons.lock_rounded, color: Colors.grey))
            : Image.network(snap.data!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image_outlined, color: Colors.grey))),
      );
    } else {
      preview = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_a_photo_rounded, color: _green),
          SizedBox(height: 4),
          Text(
            'Tap to add'.tr,
            style: TextStyle(
              fontSize: 11.5,
              color: _green,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
    }
    return Semantics(
      button: true,
      label:
          '$label, ${has ? 'uploaded, tap to replace' : 'missing, tap to add'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onPick,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                Text(
                  has ? 'Replace' : (required ? 'Required' : 'Optional'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: has
                        ? _green
                        : (required ? Colors.red.shade700 : Colors.grey),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            AspectRatio(
              aspectRatio: 1.6,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: has ? _green : Colors.grey.shade300,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: preview,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
