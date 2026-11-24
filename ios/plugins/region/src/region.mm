// Daily Sudoku region plugin for iOS / iPadOS.
//
// Godot's OS.get_locale() on iOS returns the first *preferred language*
// (for example "en" or "en_GB"), not the device's *region*, so a phone set to
// Language = English (UK) and Region = United States looks non-US to the game.
// This plugin reads the region iOS itself uses for date formats and hands it to
// GDScript through an environment variable, read by Daily.style_from_system().
//
// No Godot headers are used, so one binary serves debug and release exports and
// survives Godot upgrades. Godot's generated plugin glue declares the functions
// below as `extern void name();` in C++, so they keep C++ linkage.

#import <Foundation/Foundation.h>

#include <stdlib.h>

static const char *const REGION_ENV = "DAILY_SUDOKU_REGION";

void daily_sudoku_region_init() {
	@autoreleasepool {
		NSString *region = [[NSLocale currentLocale] objectForKey:NSLocaleCountryCode];
		if (region.length > 0) {
			setenv(REGION_ENV, region.UTF8String, 1);
		}
	}
}

void daily_sudoku_region_deinit() {
}
