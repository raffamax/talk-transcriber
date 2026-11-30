#import <AppKit/AppKit.h>
#include <unistd.h>

static int showError(NSString *message) {
    [NSApplication sharedApplication];
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Talk Transcriber";
    alert.informativeText = message;
    [alert runModal];
    return 1;
}

int main(void) {
    @autoreleasepool {
        NSString *project = [NSHomeDirectory() stringByAppendingPathComponent:
            @"Library/Application Support/Talk Transcriber/projeto"];
        NSString *launcher = [project stringByAppendingPathComponent:@"Talk Transcriber.command"];
        NSFileManager *files = [NSFileManager defaultManager];
        if (![files fileExistsAtPath:[project stringByAppendingPathComponent:@".installed"]] ||
            ![files isExecutableFileAtPath:launcher]) {
            return showError(@"Abra Talk Transcriber Installer.command no DMG para instalar o servidor e o dashboard nesta conta.");
        }

        // O Terminal exibe os logs e permite encerrar os dois serviços com Ctrl+C.
        execl("/usr/bin/open", "open", "-a", "Terminal", launcher.fileSystemRepresentation, (char *)NULL);
        return showError(@"Não foi possível abrir o Terminal.");
    }
}
