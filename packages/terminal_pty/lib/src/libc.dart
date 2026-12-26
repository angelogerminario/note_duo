// The C functions a pseudo-terminal needs, from the process's own libc (macOS, Linux), and
// the constants that differ between the two.
import 'dart:ffi';
import 'dart:io';

final DynamicLibrary _libc = DynamicLibrary.process();

final posixOpenpt = _libc.lookupFunction<Int Function(Int), int Function(int)>('posix_openpt');
final grantpt = _libc.lookupFunction<Int Function(Int), int Function(int)>('grantpt');
final unlockpt = _libc.lookupFunction<Int Function(Int), int Function(int)>('unlockpt');
final ptsnameR = _libc
    .lookupFunction<Int Function(Int, Pointer<Uint8>, Size), int Function(int, Pointer<Uint8>, int)>(
      'ptsname_r',
    );
final openPath = _libc
    .lookupFunction<
      Int Function(Pointer<Uint8>, Int, VarArgs<(Int,)>),
      int Function(Pointer<Uint8>, int, int)
    >('open');
final closeFd = _libc.lookupFunction<Int Function(Int), int Function(int)>('close');
final readFd = _libc
    .lookupFunction<IntPtr Function(Int, Pointer<Uint8>, Size), int Function(int, Pointer<Uint8>, int)>(
      'read',
    );
final writeFd = _libc
    .lookupFunction<IntPtr Function(Int, Pointer<Uint8>, Size), int Function(int, Pointer<Uint8>, int)>(
      'write',
    );
final ioctlPointer = _libc
    .lookupFunction<
      Int Function(Int, UnsignedLong, VarArgs<(Pointer<Void>,)>),
      int Function(int, int, Pointer<Void>)
    >('ioctl');
final fcntlInt = _libc.lookupFunction<Int Function(Int, Int, VarArgs<(Int,)>), int Function(int, int, int)>(
  'fcntl',
);
final killPid = _libc.lookupFunction<Int Function(Int, Int), int Function(int, int)>('kill');
final waitPid = _libc
    .lookupFunction<Int Function(Int, Pointer<Int>, Int), int Function(int, Pointer<Int>, int)>('waitpid');

final spawnFileActionsInit = _libc.lookupFunction<Int Function(Pointer<Void>), int Function(Pointer<Void>)>(
  'posix_spawn_file_actions_init',
);
final spawnFileActionsDestroy = _libc
    .lookupFunction<Int Function(Pointer<Void>), int Function(Pointer<Void>)>(
      'posix_spawn_file_actions_destroy',
    );
final spawnFileActionsAddOpen = _libc
    .lookupFunction<
      Int Function(Pointer<Void>, Int, Pointer<Uint8>, Int, Uint16),
      int Function(Pointer<Void>, int, Pointer<Uint8>, int, int)
    >('posix_spawn_file_actions_addopen');
final spawnFileActionsAddDup2 = _libc
    .lookupFunction<Int Function(Pointer<Void>, Int, Int), int Function(Pointer<Void>, int, int)>(
      'posix_spawn_file_actions_adddup2',
    );

/// Changes the child's folder (macOS 10.15, glibc 2.29); null where libc has none.
final int Function(Pointer<Void>, Pointer<Uint8>)? spawnFileActionsAddChdir = () {
  const name = 'posix_spawn_file_actions_addchdir_np';
  if (!_libc.providesSymbol(name)) return null;
  return _libc.lookupFunction<
    Int Function(Pointer<Void>, Pointer<Uint8>),
    int Function(Pointer<Void>, Pointer<Uint8>)
  >(name);
}();
final spawnAttrInit = _libc.lookupFunction<Int Function(Pointer<Void>), int Function(Pointer<Void>)>(
  'posix_spawnattr_init',
);
final spawnAttrDestroy = _libc.lookupFunction<Int Function(Pointer<Void>), int Function(Pointer<Void>)>(
  'posix_spawnattr_destroy',
);
final spawnAttrSetFlags = _libc
    .lookupFunction<Int Function(Pointer<Void>, Short), int Function(Pointer<Void>, int)>(
      'posix_spawnattr_setflags',
    );
final spawnAttrSetSigMask = _libc
    .lookupFunction<Int Function(Pointer<Void>, Pointer<Void>), int Function(Pointer<Void>, Pointer<Void>)>(
      'posix_spawnattr_setsigmask',
    );
final spawnAttrSetSigDefault = _libc
    .lookupFunction<Int Function(Pointer<Void>, Pointer<Void>), int Function(Pointer<Void>, Pointer<Void>)>(
      'posix_spawnattr_setsigdefault',
    );
final spawnp = _libc
    .lookupFunction<
      Int Function(
        Pointer<Int>,
        Pointer<Uint8>,
        Pointer<Void>,
        Pointer<Void>,
        Pointer<Pointer<Uint8>>,
        Pointer<Pointer<Uint8>>,
      ),
      int Function(
        Pointer<Int>,
        Pointer<Uint8>,
        Pointer<Void>,
        Pointer<Void>,
        Pointer<Pointer<Uint8>>,
        Pointer<Pointer<Uint8>>,
      )
    >('posix_spawnp');

final Pointer<Int> Function() _errnoLocation = _libc
    .lookupFunction<Pointer<Int> Function(), Pointer<Int> Function()>(
      Platform.isMacOS ? '__error' : '__errno_location',
    );

/// The last C call's error number (read right after the call).
int get errno => _errnoLocation().value;

const eintr = 4;
const oRdwr = 2;
final oNoctty = Platform.isMacOS ? 0x20000 : 0x100;
final oCloexec = Platform.isMacOS ? 0x01000000 : 0x80000;
const fSetfd = 2, fdCloexec = 1;
final tiocswinsz = Platform.isMacOS ? 0x80087467 : 0x5414;

const spawnSetSigDef = 0x04, spawnSetSigMask = 0x08;
final spawnSetSid = Platform.isMacOS ? 0x0400 : 0x80;

/// macOS: every descriptor not named in the file actions is closed in the child.
const spawnCloexecDefault = 0x4000;

/// Room for a `posix_spawnattr_t`, a `posix_spawn_file_actions_t` or a `sigset_t` on either
/// system (glibc's attributes are the biggest, 336 bytes).
const opaqueSize = 512;

const sighup = 1, sigint = 2, sigquit = 3, sigkill = 9, sigpipe = 13, sigterm = 15;
final sigchld = Platform.isMacOS ? 20 : 17;
final sigtstp = Platform.isMacOS ? 18 : 20;
const sigttin = 21, sigttou = 22;

/// Sets [signal]'s bit in a zeroed `sigset_t` (bit `signal - 1`, in bytes, on both systems).
void addSignal(Pointer<Uint8> set, int signal) => set[(signal - 1) ~/ 8] |= 1 << ((signal - 1) % 8);

final getuid = _libc.lookupFunction<Uint32 Function(), int Function()>('getuid');
final getpwuid = _libc.lookupFunction<Pointer<Void> Function(Uint32), Pointer<Void> Function(int)>(
  'getpwuid',
);

/// Where `struct passwd`'s `pw_shell` is, counted in pointer-sized fields (64-bit): after
/// name, password, uid and gid (one field together), then macOS's `pw_change` and `pw_class`,
/// `pw_gecos` and `pw_dir`.
final passwdShellField = Platform.isMacOS ? 7 : 5;
