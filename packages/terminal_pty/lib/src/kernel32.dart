// The Windows functions a pseudo console needs (kernel32.dll), and their structures. Handles
// are passed as plain integers (IntPtr) so they can go to worker isolates.
import 'dart:ffi';

final DynamicLibrary _k32 = DynamicLibrary.open('kernel32.dll');

/// A console's size, in character cells (passed by value).
final class Coord extends Struct {
  @Int16()
  external int x;
  @Int16()
  external int y;
}

/// `STARTUPINFOW` (104 bytes on 64-bit Windows).
final class StartupInfo extends Struct {
  @Uint32()
  external int cb;
  external Pointer<Void> reserved;
  external Pointer<Void> desktop;
  external Pointer<Void> title;
  @Uint32()
  external int x;
  @Uint32()
  external int y;
  @Uint32()
  external int xSize;
  @Uint32()
  external int ySize;
  @Uint32()
  external int xCountChars;
  @Uint32()
  external int yCountChars;
  @Uint32()
  external int fillAttribute;
  @Uint32()
  external int flags;
  @Uint16()
  external int showWindow;
  @Uint16()
  external int reserved2Size;
  external Pointer<Void> reserved2;
  @IntPtr()
  external int stdInput;
  @IntPtr()
  external int stdOutput;
  @IntPtr()
  external int stdError;
}

/// `STARTUPINFOEXW`: [StartupInfo] and the attribute list (the pseudo console).
final class StartupInfoEx extends Struct {
  external StartupInfo startupInfo;
  external Pointer<Void> attributeList;
}

/// `PROCESS_INFORMATION`.
final class ProcessInformation extends Struct {
  @IntPtr()
  external int process;
  @IntPtr()
  external int thread;
  @Uint32()
  external int processId;
  @Uint32()
  external int threadId;
}

final createPipe = _k32
    .lookupFunction<
      Int32 Function(Pointer<IntPtr>, Pointer<IntPtr>, Pointer<Void>, Uint32),
      int Function(Pointer<IntPtr>, Pointer<IntPtr>, Pointer<Void>, int)
    >('CreatePipe');
final createPseudoConsole = _k32
    .lookupFunction<
      Int32 Function(Coord, IntPtr, IntPtr, Uint32, Pointer<IntPtr>),
      int Function(Coord, int, int, int, Pointer<IntPtr>)
    >('CreatePseudoConsole');
final resizePseudoConsole = _k32.lookupFunction<Int32 Function(IntPtr, Coord), int Function(int, Coord)>(
  'ResizePseudoConsole',
);
final closePseudoConsole = _k32.lookupFunction<Void Function(IntPtr), void Function(int)>(
  'ClosePseudoConsole',
);
final initializeProcThreadAttributeList = _k32
    .lookupFunction<
      Int32 Function(Pointer<Void>, Uint32, Uint32, Pointer<Size>),
      int Function(Pointer<Void>, int, int, Pointer<Size>)
    >('InitializeProcThreadAttributeList');
final updateProcThreadAttribute = _k32
    .lookupFunction<
      Int32 Function(Pointer<Void>, Uint32, UintPtr, Pointer<Void>, Size, Pointer<Void>, Pointer<Size>),
      int Function(Pointer<Void>, int, int, Pointer<Void>, int, Pointer<Void>, Pointer<Size>)
    >('UpdateProcThreadAttribute');
final deleteProcThreadAttributeList = _k32
    .lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
      'DeleteProcThreadAttributeList',
    );
final createProcess = _k32
    .lookupFunction<
      Int32 Function(
        Pointer<Uint16>,
        Pointer<Uint16>,
        Pointer<Void>,
        Pointer<Void>,
        Int32,
        Uint32,
        Pointer<Void>,
        Pointer<Uint16>,
        Pointer<StartupInfoEx>,
        Pointer<ProcessInformation>,
      ),
      int Function(
        Pointer<Uint16>,
        Pointer<Uint16>,
        Pointer<Void>,
        Pointer<Void>,
        int,
        int,
        Pointer<Void>,
        Pointer<Uint16>,
        Pointer<StartupInfoEx>,
        Pointer<ProcessInformation>,
      )
    >('CreateProcessW');
final readFile = _k32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Void>),
      int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
    >('ReadFile');
final writeFile = _k32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Void>),
      int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
    >('WriteFile');
final waitForSingleObject = _k32.lookupFunction<Uint32 Function(IntPtr, Uint32), int Function(int, int)>(
  'WaitForSingleObject',
);
final getExitCodeProcess = _k32
    .lookupFunction<Int32 Function(IntPtr, Pointer<Uint32>), int Function(int, Pointer<Uint32>)>(
      'GetExitCodeProcess',
    );
final terminateProcess = _k32.lookupFunction<Int32 Function(IntPtr, Uint32), int Function(int, int)>(
  'TerminateProcess',
);
final closeHandle = _k32.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
final getLastError = _k32.lookupFunction<Uint32 Function(), int Function()>('GetLastError');

const infinite = 0xFFFFFFFF;
const extendedStartupInfoPresent = 0x00080000;
const createUnicodeEnvironment = 0x00000400;
const startfUseStdHandles = 0x00000100;
const procThreadAttributePseudoConsole = 0x00020016;

/// `INVALID_HANDLE_VALUE`.
const invalidHandle = -1;
