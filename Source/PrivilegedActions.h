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

@interface PrivilegedActions : NSObject

/// Runs the commands as root in a single shell invocation, asking the user for
/// an administrator password once. Each command is an argument vector whose
/// first element is the absolute path of the tool. Commands run in order and
/// stop at the first failure. Returns NO if the user cancels or a command fails.
+ (BOOL)runCommands:(NSArray<NSArray<NSString *> *> *)commands prompt:(NSString *)prompt;

+ (BOOL)makeWritableForCurrentUser:(NSString *)path prompt:(NSString *)prompt;

+ (NSArray<NSString *> *)removeCommandForPath:(NSString *)path;
+ (NSArray<NSString *> *)copyCommandFrom:(NSString *)source to:(NSString *)destination;
+ (NSArray<NSString *> *)moveCommandFrom:(NSString *)source to:(NSString *)destination;
+ (NSArray<NSString *> *)makeWritableCommandForPath:(NSString *)path user:(NSString *)user;

/// Building blocks, exposed for tests.
+ (NSString *)shellQuote:(NSString *)argument;
+ (NSString *)shellCommandForCommands:(NSArray<NSArray<NSString *> *> *)commands;
+ (NSString *)appleScriptSourceForShellCommand:(NSString *)shellCommand
										prompt:(NSString *)prompt
									privileged:(BOOL)privileged;
+ (BOOL)runAppleScriptSource:(NSString *)source;

@end
