/***************************************************************************
 *   Copyright (C) 2009-2013 by Clockwise   *
 *   copyright@clockwise.ee   *
 *                                                                         *
 *   This program is free software; you can redistribute it and/or modify  *
 *   it under the terms of the GNU General Public License as published by  *
 *   the Free Software Foundation; either version 2 of the License, or     *
 *   (at your option) any later version.                                   *
 *                                                                         *
 *   This program is distributed in the hope that it will be useful,       *
 *   but WITHOUT ANY WARRANTY; without even the implied warranty of        *
 *   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the         *
 *   GNU General Public License for more details.                          *
 *                                                                         *
 *   You should have received a copy of the GNU General Public License     *
 *   along with this program; if not, write to the                         *
 *   Free Software Foundation, Inc.,                                       *
 *   59 Temple Place - Suite 330, Boston, MA  02111-1307, USA.             *
 ***************************************************************************/

#import "PrivilegedActions.h"

static NSString * const RemoveTool = @"/bin/rm";
static NSString * const CopyTool = @"/bin/cp";
static NSString * const MoveTool = @"/bin/mv";
static NSString * const ChmodTool = @"/bin/chmod";
static NSString * const EndOfOptions = @"--";
static NSString * const CommandSeparator = @" && ";
static NSString * const TestCaseClassName = @"XCTestCase";

@implementation PrivilegedActions

+ (BOOL)runCommands:(NSArray<NSArray<NSString *> *> *)commands prompt:(NSString *)prompt
{
	if ([commands count] == 0) {
		return YES;
	}
	// Unit tests must never raise an administrator password dialog.
	if (NSClassFromString(TestCaseClassName) != nil) {
		return NO;
	}

	NSString *shellCommand = [self shellCommandForCommands:commands];
	logDebug(@"Running privileged command: %@", shellCommand);

	NSString *source = [self appleScriptSourceForShellCommand:shellCommand prompt:prompt privileged:YES];
	return [self runAppleScriptSource:source];
}

+ (BOOL)makeWritableForCurrentUser:(NSString *)path prompt:(NSString *)prompt
{
	logDebug(@"Making %@ writable for user %@", path, NSUserName());
	return [self runCommands:@[[self makeWritableCommandForPath:path user:NSUserName()]] prompt:prompt];
}

+ (NSArray<NSString *> *)removeCommandForPath:(NSString *)path
{
	return @[RemoveTool, @"-fr", EndOfOptions, path];
}

+ (NSArray<NSString *> *)copyCommandFrom:(NSString *)source to:(NSString *)destination
{
	return @[CopyTool, EndOfOptions, source, destination];
}

+ (NSArray<NSString *> *)moveCommandFrom:(NSString *)source to:(NSString *)destination
{
	return @[MoveTool, @"-f", EndOfOptions, source, destination];
}

+ (NSArray<NSString *> *)makeWritableCommandForPath:(NSString *)path user:(NSString *)user
{
	NSString *entry = [NSString stringWithFormat:@"user:%@:allow write", user];
	return @[ChmodTool, @"+a", entry, path];
}

// Wraps the argument in single quotes, the only shell quoting in which no
// character is special. An embedded single quote closes the quoting, adds an
// escaped quote and reopens it.
+ (NSString *)shellQuote:(NSString *)argument
{
	NSString *escaped = [argument stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"];
	return [NSString stringWithFormat:@"'%@'", escaped];
}

+ (NSString *)shellCommandForCommands:(NSArray<NSArray<NSString *> *> *)commands
{
	NSMutableArray<NSString *> *lines = [NSMutableArray arrayWithCapacity:[commands count]];
	for (NSArray<NSString *> *command in commands) {
		NSMutableArray<NSString *> *words = [NSMutableArray arrayWithCapacity:[command count]];
		for (NSString *word in command) {
			[words addObject:[self shellQuote:word]];
		}
		[lines addObject:[words componentsJoinedByString:@" "]];
	}
	return [lines componentsJoinedByString:CommandSeparator];
}

+ (NSString *)appleScriptSourceForShellCommand:(NSString *)shellCommand
										prompt:(NSString *)prompt
									privileged:(BOOL)privileged
{
	NSMutableString *source = [NSMutableString stringWithFormat:@"do shell script %@",
							   [self appleScriptStringLiteral:shellCommand]];
	if (privileged) {
		if ([prompt length] > 0) {
			[source appendFormat:@" with prompt %@", [self appleScriptStringLiteral:prompt]];
		}
		[source appendString:@" with administrator privileges"];
	}
	return source;
}

// Backslash and double quote are the only characters an AppleScript string
// literal treats specially. Line breaks are spliced in as constants so the
// literal stays on one line.
+ (NSString *)appleScriptStringLiteral:(NSString *)string
{
	NSString *escaped = [string stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
	escaped = [escaped stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
	escaped = [escaped stringByReplacingOccurrencesOfString:@"\r" withString:@"\" & return & \""];
	escaped = [escaped stringByReplacingOccurrencesOfString:@"\n" withString:@"\" & linefeed & \""];
	return [NSString stringWithFormat:@"\"%@\"", escaped];
}

// NSAppleScript is only safe on the main thread.
+ (BOOL)runAppleScriptSource:(NSString *)source
{
	__block BOOL succeeded = NO;
	void (^run)(void) = ^{
		NSDictionary *errorInfo = nil;
		NSAppleScript *script = [[NSAppleScript alloc] initWithSource:source];
		NSAppleEventDescriptor *result = [script executeAndReturnError:&errorInfo];
		succeeded = result != nil;
		if (!succeeded) {
			logError(@"Command failed: %@", errorInfo[NSAppleScriptErrorMessage]);
		}
	};

	if ([NSThread isMainThread]) {
		run();
	} else {
		dispatch_sync(dispatch_get_main_queue(), run);
	}
	return succeeded;
}

@end
