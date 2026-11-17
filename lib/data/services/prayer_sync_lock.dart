import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class PrayerSyncLockTimeout implements Exception {
  const PrayerSyncLockTimeout();
}

/// Serializes notification reconciliation across Flutter engines and processes.
/// The lock file is deliberately never removed: unlinking it could let two
/// callers lock different inodes under the same name.
class PrayerSyncLock {
  PrayerSyncLock({Directory? directory}) : _directory = directory;

  final Directory? _directory;
  static const _fileName = 'prayer_notification_sync.lock';

  Future<T> withLock<T>(
    Future<T> Function() action, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (!Platform.isAndroid && !Platform.isWindows) return action();

    final directory = _directory ?? await getApplicationSupportDirectory();
    final file = File('${directory.path}${Platform.pathSeparator}$_fileName');
    await file.create(recursive: true);

    if (Platform.isAndroid) {
      return _withAndroidLock(file.path, action, timeout);
    }
    return _withWindowsLock(file, action, timeout);
  }

  Future<T> _withWindowsLock<T>(
    File file,
    Future<T> Function() action,
    Duration timeout,
  ) async {
    final handle = await file.open(mode: FileMode.append);
    final watch = Stopwatch()..start();
    var locked = false;
    try {
      while (!locked) {
        try {
          await handle.lock(FileLock.exclusive);
          locked = true;
        } on FileSystemException {
          if (watch.elapsed >= timeout) throw const PrayerSyncLockTimeout();
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
      return await action();
    } finally {
      if (locked) await handle.unlock();
      await handle.close();
    }
  }

  Future<T> _withAndroidLock<T>(
    String path,
    Future<T> Function() action,
    Duration timeout,
  ) async {
    final native = _AndroidFlock();
    final fd = native.openReadOnly(path);
    final watch = Stopwatch()..start();
    var locked = false;
    try {
      while (!locked) {
        locked = native.tryLock(fd);
        if (!locked) {
          if (watch.elapsed >= timeout) throw const PrayerSyncLockTimeout();
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
      return await action();
    } finally {
      if (locked) native.unlock(fd);
      native.close(fd);
    }
  }
}

/// Linux flock locks an open file description, unlike Dart's POSIX file lock,
/// which is process-scoped and allows separate isolates to enter together.
class _AndroidFlock {
  _AndroidFlock() : _libc = DynamicLibrary.open('libc.so') {
    _open = _libc.lookupFunction<Int32 Function(Pointer<Uint8>, Int32),
        int Function(Pointer<Uint8>, int)>('open');
    _flock = _libc.lookupFunction<Int32 Function(Int32, Int32),
        int Function(int, int)>('flock');
    _close =
        _libc.lookupFunction<Int32 Function(Int32), int Function(int)>('close');
    _malloc = _libc.lookupFunction<Pointer<Void> Function(IntPtr),
        Pointer<Void> Function(int)>('malloc');
    _free = _libc.lookupFunction<Void Function(Pointer<Void>),
        void Function(Pointer<Void>)>('free');
  }

  final DynamicLibrary _libc;
  late final int Function(Pointer<Uint8>, int) _open;
  late final int Function(int, int) _flock;
  late final int Function(int) _close;
  late final Pointer<Void> Function(int) _malloc;
  late final void Function(Pointer<Void>) _free;

  int openReadOnly(String path) {
    final bytes = utf8.encode(path);
    final allocation = _malloc(bytes.length + 1);
    if (allocation == nullptr) throw StateError('Cannot allocate lock path');
    final pointer = allocation.cast<Uint8>();
    try {
      final pathBytes = pointer.asTypedList(bytes.length + 1);
      pathBytes.setAll(0, bytes);
      pathBytes[bytes.length] = 0;
      final fd = _open(pointer, 2); // O_RDWR; file already exists
      if (fd < 0) throw FileSystemException('Cannot open prayer sync lock');
      return fd;
    } finally {
      _free(allocation);
    }
  }

  bool tryLock(int fd) => _flock(fd, 2 | 4) == 0; // LOCK_EX | LOCK_NB
  void unlock(int fd) {
    _flock(fd, 8); // LOCK_UN
  }

  void close(int fd) {
    _close(fd);
  }
}
