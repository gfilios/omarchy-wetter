#include "Native.h"
#import <AppKit/AppKit.h>
#import <ServiceManagement/ServiceManagement.h>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QWindow>

static NSString *words(const Native *n, NSString *de, NSString *en) { return n->language().startsWith("de") ? de : en; }

@interface WetterTarget : NSObject <NSMenuDelegate>
@property(nonatomic, assign) Native *native;
@property(nonatomic, strong) NSStatusItem *item;
@end

@implementation WetterTarget
- (void)press:(id)sender {
    (void)sender;
    NSEvent *e = NSApp.currentEvent;
    if (e.type == NSEventTypeRightMouseDown || (e.modifierFlags & NSEventModifierFlagControl)) [self showMenu];
    else if (e.type == NSEventTypeOtherMouseDown) emit self.native->previewRequested();
    else emit self.native->clicked();
}
- (void)showMenu {
    NSMenu *menu = [NSMenu new];
    menu.delegate = self;
    [self add:words(self.native, @"Aktualisieren", @"Refresh") action:@selector(refresh:) to:menu];
    [self add:words(self.native, @"Himmel-Vorschau", @"Preview Skies") action:@selector(preview:) to:menu];
    [menu addItem:NSMenuItem.separatorItem];
    NSMenuItem *login = [self add:words(self.native, @"Beim Anmelden starten", @"Start at Login") action:@selector(login:) to:menu];
    login.state = SMAppService.mainAppService.status == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:NSMenuItem.separatorItem];
    [self add:words(self.native, @"Wetter beenden", @"Quit Wetter") action:@selector(quit:) to:menu];
    // Only for this click, so the left button keeps opening the card
    self.item.menu = menu;
    [self.item.button performClick:nil];
}
- (void)menuDidClose:(NSMenu *)menu { (void)menu; self.item.menu = nil; }
- (NSMenuItem *)add:(NSString *)title action:(SEL)action to:(NSMenu *)menu {
    NSMenuItem *i = [menu addItemWithTitle:title action:action keyEquivalent:@""];
    i.target = self;
    return i;
}
- (void)refresh:(id)sender { (void)sender; emit self.native->refreshRequested(); }
- (void)preview:(id)sender { (void)sender; emit self.native->previewRequested(); }
- (void)quit:(id)sender { (void)sender; QCoreApplication::quit(); }
- (void)login:(id)sender {
    (void)sender;
    SMAppService *service = SMAppService.mainAppService;
    NSError *error = nil;
    BOOL ok = service.status == SMAppServiceStatusEnabled ? [service unregisterAndReturnError:&error] : [service registerAndReturnError:&error];
    if (service.status == SMAppServiceStatusRequiresApproval) { [SMAppService openSystemSettingsLoginItems]; return; }
    if (ok) return;
    NSAlert *alert = [NSAlert new];
    alert.messageText = words(self.native, @"Der Autostart ließ sich nicht ändern.", @"Could not change the login item.");
    alert.informativeText = error.localizedDescription ?: @"";
    [NSApp activateIgnoringOtherApps:YES];
    [alert runModal];
}
- (void)displayOptions:(NSNotification *)n { (void)n; emit self.native->reduceMotionChanged(); }
@end

struct Native::Private { WetterTarget *target; NSStatusItem *item; id monitor; };

Native::Native(QObject *parent) : QObject(parent), d(new Private) {
    d->item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    d->item.autosaveName = @"Wetter";
    d->target = [WetterTarget new];
    d->target.native = this;
    d->target.item = d->item;
    NSStatusBarButton *b = d->item.button;
    b.target = d->target;
    b.action = @selector(press:);
    b.imagePosition = NSImageLeading;
    [b sendActionOn:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskOtherMouseDown];
    // Clicks in other apps; those in the card do not arrive here
    d->monitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
        handler:^(NSEvent *) { emit clickedElsewhere(); }];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:d->target selector:@selector(displayOptions:)
        name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];
}

Native::~Native() {
    [NSEvent removeMonitor:d->monitor];
    [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:d->target];
    [NSStatusBar.systemStatusBar removeStatusItem:d->item];
    delete d;
}

bool Native::reduceMotion() const { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }

QString Native::language() const {
    const QStringList all = QLocale::system().uiLanguages();
    return all.isEmpty() ? QStringLiteral("en") : QString(all.first()).replace('-', '_');
}

QString Native::dataPath() const {
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/gfilios.wetter";
}

QString Native::read(const QString &path) const {
    QFile f(QFile::exists(path) ? path : QUrl::fromPercentEncoding(path.toUtf8()));
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

bool Native::write(const QString &path, const QString &text) const {
    QDir().mkpath(QFileInfo(path).path());
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(text.toUtf8());
    return f.commit();
}

void Native::setStatus(const QString &glyph, const QString &text, bool active, const QString &tooltip) {
    // Drawn as a template, so macOS picks the color that fits the menu bar;
    // orange while an official warning is in force
    NSFont *font = [NSFont fontWithName:@"SymbolsNF" size:17] ?: [NSFont systemFontOfSize:15];
    NSAttributedString *s = [[NSAttributedString alloc] initWithString:glyph.toNSString()
        attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: active ? NSColor.systemOrangeColor : NSColor.blackColor}];
    const NSRect ink = [s boundingRectWithSize:NSMakeSize(100, 100) options:NSStringDrawingUsesDeviceMetrics];
    const NSSize size = NSMakeSize(ceil(ink.size.width) + 1, 18);
    NSImage *image = [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect r) {
        [s drawWithRect:NSMakeRect(NSMidX(r) - NSMidX(ink), NSMidY(r) - NSMidY(ink), 0, 0) options:0 context:nil];
        return YES;
    }];
    [image setTemplate:!active];
    NSStatusBarButton *b = d->item.button;
    b.image = image;
    b.title = text.toNSString();
    b.toolTip = tooltip.toNSString();
    b.accessibilityLabel = [NSString stringWithFormat:@"%@ %@", tooltip.toNSString(), text.toNSString()];
}

// AppKit counts from the bottom of the first screen, Qt from its top
static QRectF flipped(NSRect r) {
    return QRectF(r.origin.x, NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(r), r.size.width, r.size.height);
}
QRectF Native::anchor() const { return flipped(d->item.button.window.frame); }
QRectF Native::screenArea() const { return flipped((d->item.button.window.screen ?: NSScreen.mainScreen).visibleFrame); }

void Native::activate(QWindow *window) const {
    NSWindow *w = ((__bridge NSView *)reinterpret_cast<void *>(window->winId())).window;
    w.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenAuxiliary;
    w.level = NSPopUpMenuWindowLevel;
    // Takes the keyboard without making the app in front step back
    w.styleMask |= NSWindowStyleMaskNonactivatingPanel;
    w.hidesOnDeactivate = NO;
    [NSApp unhideWithoutActivation];
    [w makeKeyAndOrderFront:nil];
    [w invalidateShadow];
}
void Native::highlight(bool on) const { [d->item.button highlight:on]; }
void Native::giveBackFocus() const { if (NSApp.active) [NSApp hide:nil]; }
