#ifndef RUNNER_WINDOW_PLACEMENT_H_
#define RUNNER_WINDOW_PLACEMENT_H_

#include <windows.h>

// Where the window was last time, in this user's registry.

// Writes it (the window is closing).
void SaveWindowPlacement(HWND window);

// Shows |window| there, maximized if it was; where it was made when there is none.
void ShowWindowWhereItWas(HWND window);

#endif  // RUNNER_WINDOW_PLACEMENT_H_
