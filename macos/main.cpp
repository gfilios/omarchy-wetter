#include <cstdio>
#include <unistd.h>
#include <QCommandLineParser>
#include <QDir>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include "Io.h"
#include "Native.h"

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName("Wetter");
    app.setQuitOnLastWindowClosed(false);
    QQuickWindow::setDefaultAlphaBuffer(true);

    QCommandLineParser args;
    args.addHelpOption();
    args.addOption({"shots", "Saves a picture of every sky and of the radar map in <folder>, then quits.", "folder"});
    args.process(app);

    const QString root = QDir::cleanPath(app.applicationDirPath() + "/../Resources");
    for (const QFileInfo &f : QDir(root + "/fonts").entryInfoList({"*.ttf"})) QFontDatabase::addApplicationFont(f.filePath());
    // The weather symbols lie in a private area, which no script claims
    for (auto script : {QChar::Script_Common, QChar::Script_Latin})
        QFontDatabase::addApplicationFallbackFontFamily(script, "Symbols Nerd Font");

    const auto url = [&](const char *file) { return QUrl::fromLocalFile(root + "/qml/" + file); };
    qmlRegisterType<StdioCollector>("Quickshell.Io", 1, 0, "StdioCollector");
    qmlRegisterType<SplitParser>("Quickshell.Io", 1, 0, "SplitParser");
    qmlRegisterType<Process>("Quickshell.Io", 1, 0, "Process");
    qmlRegisterUncreatableType<Collector>("Quickshell.Io", 1, 0, "Collector", "abstract");
    qmlRegisterType(url("FileView.qml"), "Quickshell.Io", 1, 0, "FileView");
    qmlRegisterType(url("Translations.qml"), "qs.Commons", 1, 0, "Translations");
    qmlRegisterSingletonType(url("Style.qml"), "qs.Commons", 1, 0, "Style");
    qmlRegisterSingletonType(url("I18n.qml"), "qs.Commons", 1, 0, "I18n");
    int code;
    {
        Native native;
        qmlRegisterSingletonInstance("Wetter.Native", 1, 0, "Native", &native);

        QQmlApplicationEngine engine;
        engine.rootContext()->setContextProperty("shotsFolder", args.isSet("shots") ? QDir(args.value("shots")).absolutePath() : QString());
        QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
        engine.load(QUrl::fromLocalFile(root + "/wetter/Main.qml"));
        code = app.exec();
    }
    // Qt can wait forever here for a pooled thread that drew the radar map.
    // Everything is saved and closed by now, so leave without waiting.
    fflush(nullptr);
    _exit(code);
}
