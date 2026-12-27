import 'package:path/path.dart' as p;

import 'native_bridge.dart';

/// File-type intake rules aligned with upstream `hanxi/cups-web`
/// (`cmd/server/file_utils.go`, `frontend/src/components/print/FileUpload.vue`,
/// and `frontend/src/utils/{file,photo-upload}.js`).
abstract final class SupportedPrintFiles {
  static const Set<String> pdfExtensions = {'pdf'};
  static const Set<String> ofdExtensions = {'ofd'};
  static const Set<String> officeExtensions = {
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
  };
  static const Set<String> photoExtensions = {
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'bmp',
    'tif',
    'tiff',
    'heic',
    'heif',
  };
  static const Set<String> textExtensions = {'txt', 'md', 'html', 'htm'};

  static const Set<String> printableExtensions = {
    ...pdfExtensions,
    ...ofdExtensions,
    ...officeExtensions,
    ...photoExtensions,
    ...textExtensions,
  };

  static const Set<String> invoiceExtensions = {
    ...pdfExtensions,
    ...ofdExtensions,
    ...photoExtensions,
  };

  static const List<String> printableExtensionsList = [
    'pdf',
    'ofd',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'bmp',
    'tif',
    'tiff',
    'heic',
    'heif',
    'txt',
    'md',
    'html',
    'htm',
  ];

  static const List<String> photoExtensionsList = [
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'bmp',
    'tif',
    'tiff',
    'heic',
    'heif',
  ];

  static const List<String> invoiceExtensionsList = [
    'pdf',
    'ofd',
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'bmp',
    'tif',
    'tiff',
    'heic',
    'heif',
  ];

  static const Set<String> _officeMimeTypes = {
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  };

  static const Set<String> _textMimeTypes = {
    'text/plain',
    'text/markdown',
    'text/x-markdown',
    'text/html',
  };

  /// MIME types passed to Android SAF / document pickers for printable files.
  static const List<String> printablePickerMimeTypes = [
    'application/pdf',
    'application/ofd',
    'application/vnd.ofd',
    'image/*',
    'text/plain',
    'text/markdown',
    'text/html',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  ];

  static const List<String> photoPickerMimeTypes = ['image/*'];

  static const List<String> invoicePickerMimeTypes = [
    'application/pdf',
    'application/ofd',
    'application/vnd.ofd',
    'image/*',
  ];

  static const String printableFormatsHint = 'PDF、OFD、Office、图片或纯文本';

  static String extensionOf(String filename) {
    final ext = p.extension(filename).toLowerCase();
    return ext.startsWith('.') ? ext.substring(1) : ext;
  }

  static String _normalizeMime(String mimeType) {
    final semi = mimeType.indexOf(';');
    final clean = semi >= 0 ? mimeType.substring(0, semi) : mimeType;
    return clean.trim().toLowerCase();
  }

  /// Returns whether a file can be recognized and printed by `hanxi/cups-web`.
  static bool isPrintable({required String filename, String mimeType = ''}) {
    final ext = extensionOf(filename);
    if (ext.isNotEmpty) {
      return printableExtensions.contains(ext);
    }
    final mime = _normalizeMime(mimeType);
    if (mime.isEmpty) return false;
    return mime == 'application/pdf' ||
        mime == 'application/ofd' ||
        mime == 'application/vnd.ofd' ||
        mime.startsWith('image/') ||
        _officeMimeTypes.contains(mime) ||
        _textMimeTypes.contains(mime);
  }

  static bool isPhoto({required String filename, String mimeType = ''}) {
    final ext = extensionOf(filename);
    if (ext.isNotEmpty) {
      return photoExtensions.contains(ext);
    }
    return _normalizeMime(mimeType).startsWith('image/');
  }

  static bool isInvoiceSupported({
    required String filename,
    String mimeType = '',
  }) {
    final ext = extensionOf(filename);
    if (ext.isNotEmpty) {
      return invoiceExtensions.contains(ext);
    }
    final mime = _normalizeMime(mimeType);
    return mime == 'application/pdf' ||
        mime == 'application/ofd' ||
        mime == 'application/vnd.ofd' ||
        mime.startsWith('image/');
  }

  static ({List<NativeFileInfo> accepted, List<NativeFileInfo> rejected})
  partitionPrintable(List<NativeFileInfo> files) {
    final accepted = <NativeFileInfo>[];
    final rejected = <NativeFileInfo>[];
    for (final f in files) {
      if (isPrintable(filename: f.filename, mimeType: f.mimeType)) {
        accepted.add(f);
      } else {
        rejected.add(f);
      }
    }
    return (accepted: accepted, rejected: rejected);
  }

  static ({List<NativeFileInfo> accepted, List<NativeFileInfo> rejected})
  partitionInvoiceFiles(List<NativeFileInfo> files) {
    final accepted = <NativeFileInfo>[];
    final rejected = <NativeFileInfo>[];
    for (final f in files) {
      if (isInvoiceSupported(filename: f.filename, mimeType: f.mimeType)) {
        accepted.add(f);
      } else {
        rejected.add(f);
      }
    }
    return (accepted: accepted, rejected: rejected);
  }

  static String formatRejectedNames(List<NativeFileInfo> rejected) {
    if (rejected.isEmpty) return '';
    if (rejected.length <= 2) {
      return rejected.map((e) => e.filename).join('、');
    }
    return '${rejected.first.filename} 等 ${rejected.length} 个文件';
  }
}
