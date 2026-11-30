/***************************************************************************
 *   Copyright (C) 2009-2012 by Clockwise   *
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

#import "StructureConverter.h"
#import "PrivilegedActions.h"
#import "FileUtil.h"
#import "Preferences.h"

#define Version04DataDirectory @"/etc/gasmask/"
#define HostsOriginalLocation @"/etc/hosts"

static NSString * const RestoredHostsSuffix = @".gasmask-restore";
static NSString * const Version04ConversionPrompt = @"Gas Mask needs to convert data from version 0.4.\n";

@interface StructureConverter(Private)
- (BOOL)isVersion04Structure;
- (BOOL)isOriginalStructure;
- (void)copy04FilesToDataDirectory;
- (void)createDataFolders;
- (void)createDataFolder:(NSString*)path;
- (void)copyOriginalHostsFileToDataDirectory;
@end

@implementation StructureConverter

- (id)init
{
	self = [super init];
	return self;
}

- (void)convertToCurrent
{
	BOOL originalStructure = [self isOriginalStructure];
	
	[self createDataFolders];
	
	if ([self isVersion04Structure]) {
		logDebug(@"Has version 0.4 structure");
		
		// Copying needs no privileges and is safe to repeat, so it goes first.
		// Everything that needs root then runs behind a single password prompt.
		[self copy04FilesToDataDirectory];

		NSString *linkTarget = [[NSFileManager defaultManager] destinationOfSymbolicLinkAtPath:HostsOriginalLocation error:nil];
		if (linkTarget == nil) {
			[self copyOriginalHostsFileToDataDirectory];
		}

		NSArray *commands = [StructureConverter version04CleanupCommandsWithLinkTarget:linkTarget];
		if (![PrivilegedActions runCommands:commands prompt:Version04ConversionPrompt]) {
			NSAlert *alert = [NSAlert
				alertWithMessageText:@"Unable to Convert From Version 0.4"
				defaultButton:nil
				alternateButton:nil
				otherButton:nil
				informativeTextWithFormat:@"Gas Mask is unable to convert data from version 0.4 without root privileges. Gas Mask is closing."];
			[alert runModal];
			[[NSApplication sharedApplication] terminate:self];
		}
	}
	else if (originalStructure) {
		logDebug(@"Original structure");
		[self copyOriginalHostsFileToDataDirectory];
	}
}

// Version 0.4 replaced the system hosts file with a symbolic link into its own
// data directory. Put a real file back, then drop the old directory. The copy
// lands beside the hosts file and is moved over the link, so the system is
// never left without a hosts file if a step fails.
+ (NSArray<NSArray<NSString *> *> *)version04CleanupCommandsWithLinkTarget:(NSString *)linkTarget
{
	NSMutableArray<NSArray<NSString *> *> *commands = [NSMutableArray array];
	if (linkTarget != nil) {
		NSString *staged = [HostsOriginalLocation stringByAppendingString:RestoredHostsSuffix];
		[commands addObject:[PrivilegedActions copyCommandFrom:linkTarget to:staged]];
		[commands addObject:[PrivilegedActions moveCommandFrom:staged to:HostsOriginalLocation]];
	}
	[commands addObject:[PrivilegedActions removeCommandForPath:Version04DataDirectory]];
	return commands;
}

@end

@implementation StructureConverter(Private)

- (BOOL)isVersion04Structure
{
	NSFileManager *manager = [NSFileManager defaultManager];
	return [manager fileExistsAtPath:Version04DataDirectory];
}

- (BOOL)isOriginalStructure
{
	NSFileManager *manager = [NSFileManager defaultManager];
	return ![manager fileExistsAtPath:[FileUtil dataDirectory]];
}

- (void)copy04FilesToDataDirectory
{
	NSDirectoryEnumerator *enumerator  = [[NSFileManager defaultManager] enumeratorAtPath: Version04DataDirectory];
	NSString *file;
	NSFileManager *manager = [NSFileManager defaultManager];
	
	while (file = [enumerator nextObject]) {
		logDebug(@"File: %@", file);
		NSString *source = [Version04DataDirectory stringByAppendingString:file];
		NSString *destination = [[FileUtil localHostFilesDirectory] stringByAppendingString:file];
		destination = [destination stringByAppendingPathExtension:HostsFileExtension];

		[manager copyItemAtPath:source toPath:destination error:nil];
	}
}

- (void)createDataFolders
{	
	[self createDataFolder:[FileUtil localHostFilesDirectory]];
	[self createDataFolder:[FileUtil remoteHostFilesDirectory]];
    [self createDataFolder:[FileUtil combinedHostsFilesDirectory]];
}

- (void)createDataFolder:(NSString*)path
{
	NSFileManager *manager = [NSFileManager defaultManager];
	if (![manager fileExistsAtPath:path]) {
		logDebug(@"Creating directory \"%@\"", path);
		[manager createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
	}
}

- (void)copyOriginalHostsFileToDataDirectory
{
	NSMutableString *destination = [NSMutableString new];
	[destination appendString:[FileUtil localHostFilesDirectory]];
	[destination appendString:@"Original File."];
	[destination appendString:HostsFileExtension];
	
	NSFileManager *manager = [NSFileManager defaultManager];
	[manager copyItemAtPath:HostsOriginalLocation toPath:destination error:nil];
	
	[Preferences setActiveHostsFile:destination];
}

@end
