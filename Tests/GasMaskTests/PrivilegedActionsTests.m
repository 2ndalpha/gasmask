#import <XCTest/XCTest.h>
#import "PrivilegedActions.h"
#import "StructureConverter.h"

static NSString * const AwkwardFileName = @"it's a \"test\" $HOME `id` \\ ; rm & file";
static NSString * const SystemHostsPath = @"/etc/hosts";
static NSString * const LegacyDataDirectory = @"/etc/gasmask/";

@interface PrivilegedActionsTests : XCTestCase
@property (nonatomic, copy) NSString *directory;
@end

@implementation PrivilegedActionsTests

- (void)setUp
{
    [super setUp];
    self.directory = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:self.directory
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
}

- (void)tearDown
{
    [[NSFileManager defaultManager] removeItemAtPath:self.directory error:nil];
    [super tearDown];
}

- (NSString *)pathFor:(NSString *)name
{
    return [self.directory stringByAppendingPathComponent:name];
}

- (BOOL)runUnprivileged:(NSArray<NSArray<NSString *> *> *)commands
{
    NSString *shell = [PrivilegedActions shellCommandForCommands:commands];
    NSString *source = [PrivilegedActions appleScriptSourceForShellCommand:shell prompt:nil privileged:NO];
    return [PrivilegedActions runAppleScriptSource:source];
}

#pragma mark - Quoting

- (void)testShellQuoteWrapsPlainArgument
{
    XCTAssertEqualObjects([PrivilegedActions shellQuote:@"/etc/hosts"], @"'/etc/hosts'");
}

- (void)testShellQuoteEscapesSingleQuote
{
    XCTAssertEqualObjects([PrivilegedActions shellQuote:@"a'b"], @"'a'\\''b'");
}

- (void)testShellCommandJoinsCommandsSoLaterOnesNeedEarlierSuccess
{
    NSString *shell = [PrivilegedActions shellCommandForCommands:@[@[@"/bin/a", @"x y"], @[@"/bin/b"]]];
    XCTAssertEqualObjects(shell, @"'/bin/a' 'x y' && '/bin/b'");
}

#pragma mark - Script source

- (void)testPrivilegedScriptAsksForAdministratorRightsWithPrompt
{
    NSString *source = [PrivilegedActions appleScriptSourceForShellCommand:@"'/bin/a'"
                                                                    prompt:@"Say \"hi\".\n"
                                                                privileged:YES];
    XCTAssertEqualObjects(source,
        @"do shell script \"'/bin/a'\" with prompt \"Say \\\"hi\\\".\" & linefeed & \"\" with administrator privileges");
}

- (void)testUnprivilegedScriptNeverAsksForAdministratorRights
{
    NSString *source = [PrivilegedActions appleScriptSourceForShellCommand:@"'/bin/a'" prompt:@"x" privileged:NO];
    XCTAssertEqualObjects(source, @"do shell script \"'/bin/a'\"");
}

- (void)testPrivilegedScriptCompiles
{
    NSString *shell = [PrivilegedActions shellCommandForCommands:
                       @[[PrivilegedActions copyCommandFrom:AwkwardFileName to:AwkwardFileName]]];
    NSString *source = [PrivilegedActions appleScriptSourceForShellCommand:shell
                                                                    prompt:@"Line one.\nLine \"two\" \\ end"
                                                                privileged:YES];
    NSDictionary *error = nil;
    NSAppleScript *script = [[NSAppleScript alloc] initWithSource:source];
    XCTAssertTrue([script compileAndReturnError:&error], @"%@", error);
}

#pragma mark - End to end, without privileges

- (void)testCopyAndRemoveHandleAwkwardFileNames
{
    NSString *source = [self pathFor:AwkwardFileName];
    NSString *destination = [self pathFor:[AwkwardFileName stringByAppendingString:@" copy"]];
    NSString *contents = @"127.0.0.1 localhost\n";
    [contents writeToFile:source atomically:YES encoding:NSUTF8StringEncoding error:nil];

    NSArray *commands = @[[PrivilegedActions copyCommandFrom:source to:destination],
                          [PrivilegedActions removeCommandForPath:source]];
    XCTAssertTrue([self runUnprivileged:commands]);

    NSFileManager *manager = [NSFileManager defaultManager];
    XCTAssertFalse([manager fileExistsAtPath:source]);
    XCTAssertEqualObjects([NSString stringWithContentsOfFile:destination encoding:NSUTF8StringEncoding error:nil], contents);
}

- (void)testFileNameStartingWithDashIsNotReadAsAnOption
{
    NSString *previous = [[NSFileManager defaultManager] currentDirectoryPath];
    NSString *name = @"-rf";
    [@"x" writeToFile:[self pathFor:name] atomically:YES encoding:NSUTF8StringEncoding error:nil];

    NSString *shell = [NSString stringWithFormat:@"cd %@ && %@",
                       [PrivilegedActions shellQuote:self.directory],
                       [PrivilegedActions shellCommandForCommands:@[[PrivilegedActions removeCommandForPath:name]]]];
    NSString *source = [PrivilegedActions appleScriptSourceForShellCommand:shell prompt:nil privileged:NO];

    XCTAssertTrue([PrivilegedActions runAppleScriptSource:source]);
    XCTAssertFalse([[NSFileManager defaultManager] fileExistsAtPath:[self pathFor:name]]);
    XCTAssertEqualObjects([[NSFileManager defaultManager] currentDirectoryPath], previous);
}

- (void)testFailingCommandStopsTheRestAndReportsFailure
{
    NSString *survivor = [self pathFor:@"survivor"];
    [@"x" writeToFile:survivor atomically:YES encoding:NSUTF8StringEncoding error:nil];

    BOOL result = [self runUnprivileged:@[[PrivilegedActions copyCommandFrom:[self pathFor:@"missing"] to:[self pathFor:@"out"]],
                                          [PrivilegedActions removeCommandForPath:survivor]]];

    XCTAssertFalse(result);
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:survivor]);
}

- (void)testMakeWritableGrantsWriteToUserWithSpaceInName
{
    NSArray<NSString *> *command = [PrivilegedActions makeWritableCommandForPath:SystemHostsPath user:@"Jane Doe"];
    XCTAssertEqualObjects(command, (@[@"/bin/chmod", @"+a", @"user:Jane Doe:allow write", SystemHostsPath]));
}

- (void)testMakeWritableAddsAccessEntryForCurrentUser
{
    NSString *file = [self pathFor:AwkwardFileName];
    [@"x" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];

    XCTAssertTrue([self runUnprivileged:@[[PrivilegedActions makeWritableCommandForPath:file user:NSUserName()]]]);

    NSTask *task = [NSTask new];
    task.launchPath = @"/bin/ls";
    task.arguments = @[@"-le", file];
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    [task launch];
    [task waitUntilExit];
    NSString *listing = [[NSString alloc] initWithData:[[pipe fileHandleForReading] readDataToEndOfFile]
                                              encoding:NSUTF8StringEncoding];
    NSString *expected = [NSString stringWithFormat:@"user:%@ allow write", NSUserName()];
    XCTAssertTrue([listing containsString:expected], @"%@", listing);
}

#pragma mark - Guard rails

- (void)testPrivilegedRunIsRefusedUnderTests
{
    NSString *file = [self pathFor:@"keep"];
    [@"x" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];

    XCTAssertFalse([PrivilegedActions runCommands:@[[PrivilegedActions removeCommandForPath:file]] prompt:@"x"]);
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:file]);
}

- (void)testNoCommandsSucceedsWithoutRunningAnything
{
    XCTAssertTrue([PrivilegedActions runCommands:@[] prompt:@"x"]);
}

#pragma mark - Version 0.4 migration

- (void)testCleanupRestoresLinkedHostsFileBeforeRemovingLegacyDirectory
{
    NSString *target = @"/etc/gasmask/active";
    NSString *staged = @"/etc/hosts.gasmask-restore";
    NSArray *commands = [StructureConverter version04CleanupCommandsWithLinkTarget:target];
    NSArray *expected = @[[PrivilegedActions copyCommandFrom:target to:staged],
                          [PrivilegedActions moveCommandFrom:staged to:SystemHostsPath],
                          [PrivilegedActions removeCommandForPath:LegacyDataDirectory]];
    XCTAssertEqualObjects(commands, expected);
}

- (void)testStagedCopyReplacesSymbolicLinkWithRegularFile
{
    NSString *target = [self pathFor:@"active"];
    NSString *link = [self pathFor:@"hosts"];
    NSString *staged = [self pathFor:@"hosts.staged"];
    NSString *contents = @"127.0.0.1 localhost\n";
    NSFileManager *manager = [NSFileManager defaultManager];
    [contents writeToFile:target atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [manager createSymbolicLinkAtPath:link withDestinationPath:target error:nil];

    NSArray *commands = @[[PrivilegedActions copyCommandFrom:target to:staged],
                          [PrivilegedActions moveCommandFrom:staged to:link],
                          [PrivilegedActions removeCommandForPath:target]];
    XCTAssertTrue([self runUnprivileged:commands]);

    XCTAssertNil([manager destinationOfSymbolicLinkAtPath:link error:nil]);
    XCTAssertEqualObjects([NSString stringWithContentsOfFile:link encoding:NSUTF8StringEncoding error:nil], contents);
}

- (void)testFailedCopyLeavesExistingHostsLinkInPlace
{
    NSString *link = [self pathFor:@"hosts"];
    NSString *missing = [self pathFor:@"missing"];
    NSString *staged = [self pathFor:@"hosts.staged"];
    NSFileManager *manager = [NSFileManager defaultManager];
    [manager createSymbolicLinkAtPath:link withDestinationPath:missing error:nil];

    NSArray *commands = @[[PrivilegedActions copyCommandFrom:missing to:staged],
                          [PrivilegedActions moveCommandFrom:staged to:link]];
    XCTAssertFalse([self runUnprivileged:commands]);

    XCTAssertEqualObjects([manager destinationOfSymbolicLinkAtPath:link error:nil], missing);
}

- (void)testCleanupOnlyRemovesLegacyDirectoryWhenHostsFileIsRegular
{
    NSArray *commands = [StructureConverter version04CleanupCommandsWithLinkTarget:nil];
    XCTAssertEqualObjects(commands, (@[[PrivilegedActions removeCommandForPath:LegacyDataDirectory]]));
}

@end
