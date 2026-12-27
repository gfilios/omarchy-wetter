// The parts of Quickshell.Io that the card uses, on top of QProcess.
#pragma once
#include <QObject>
#include <QProcess>
#include <QQmlParserStatus>
#include <QStringList>
#undef stdout // a macro of <stdio.h>, here the name of a property

class Collector : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    virtual void begin() = 0;
    virtual void feed(const QByteArray &data) = 0;
    virtual void finish() = 0;
};

// Everything the program prints, handed over when it is done
class StdioCollector : public Collector {
    Q_OBJECT
    Q_PROPERTY(QString text READ text NOTIFY textChanged)
    Q_PROPERTY(bool waitForEnd MEMBER m_waitForEnd)
public:
    using Collector::Collector;
    QString text() const { return m_text; }
    void begin() override { m_data.clear(); }
    void feed(const QByteArray &data) override { m_data += data; }
    void finish() override;
signals:
    void textChanged();
    void streamFinished();
private:
    QByteArray m_data;
    QString m_text;
    bool m_waitForEnd = true;
};

// Line by line, as they come
class SplitParser : public Collector {
    Q_OBJECT
public:
    using Collector::Collector;
    void begin() override { m_data.clear(); }
    void feed(const QByteArray &data) override;
    void finish() override;
signals:
    void read(const QString &data);
private:
    QByteArray m_data;
};

class Process : public QObject, public QQmlParserStatus {
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    Q_PROPERTY(QStringList command MEMBER m_command NOTIFY commandChanged)
    Q_PROPERTY(bool running READ running WRITE setRunning NOTIFY runningChanged)
    Q_PROPERTY(Collector *stdout READ output WRITE setOutput NOTIFY outputChanged)
public:
    explicit Process(QObject *parent = nullptr);
    ~Process() override;
    bool running() const { return m_running; }
    void setRunning(bool on);
    Collector *output() const { return m_output; }
    void setOutput(Collector *c) { m_output = c; emit outputChanged(); }
    void classBegin() override { m_complete = false; }
    void componentComplete() override;
signals:
    void commandChanged();
    void runningChanged();
    void outputChanged();
    void exited(int exitCode, int exitStatus);
private:
    void start();
    void done(int code, int status);
    QProcess m_process;
    QStringList m_command;
    Collector *m_output = nullptr;
    bool m_running = false, m_complete = true;
};
