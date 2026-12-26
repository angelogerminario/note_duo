#ifndef RUNNER_DROP_TARGET_H_
#define RUNNER_DROP_TARGET_H_

#include <flutter_linux/flutter_linux.h>

// `noteduo/drop` (lib/platform/external_drop.dart): files, pictures and text dragged in from
// other apps, with the point they are over: `over` {x, y}, `exit`, `drop` {x, y, files, paths,
// text?}.
void drop_target_register(FlView* view);

#endif  // RUNNER_DROP_TARGET_H_
