#include "Io.h"
#include <QUrl>

void StdioCollector::finish() {
    m_text = QString::fromUtf8(m_data);
    m_data.clear();
    emit textChanged();
    emit streamFinished();
}

void SplitParser::feed(const QByteArray &data) {
    m_data += data;
    for (qsizetype end; (end = m_data.indexOf('\n')) >= 0;) {
        const QString line = QString::fromUtf8(m_data.left(end));
        m_data.remove(0, end + 1);
        emit read(line);
    }
}

void SplitParser::finish() {
    if (!m_data.isEmpty()) emit read(QString::fromUtf8(m_data));
    m_data.clear();
}

Process::Process(QObject *parent) : QObject(parent) {
    m_process.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(&m_process, &QProcess::readyReadStandardOutput, this, [this] {
        const QByteArray data = m_process.readAllStandardOutput();
        if (m_output) m_output->feed(data);
    });
    connect(&m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) { done(code, status); });
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) done(127, QProcess::CrashExit);
    });
}

Process::~Process() {
    m_process.disconnect(this);
    if (m_process.state() == QProcess::NotRunning) return;
    m_process.terminate();
    if (!m_process.waitForFinished(300)) { m_process.kill(); m_process.waitForFinished(300); }
}

void Process::componentComplete() {
    m_complete = true;
    if (m_running) start();
}

void Process::setRunning(bool on) {
    if (on == m_running) return;
    if (!on) { m_process.terminate(); return; }
    m_running = true;
    emit runningChanged();
    if (m_complete) start();
}

void Process::start() {
    if (m_output) m_output->begin();
    if (m_command.isEmpty()) { done(127, QProcess::CrashExit); return; }
    // The path comes from a URL, where a space is written %20
    const QString program = QUrl::fromPercentEncoding(m_command.first().toUtf8());
    m_process.start(program, m_command.mid(1), QIODevice::ReadOnly);
}

void Process::done(int code, int status) {
    if (m_output) {
        m_output->feed(m_process.readAllStandardOutput());
        m_output->finish();
    }
    m_running = false;
    emit runningChanged();
    emit exited(code, status);
}
