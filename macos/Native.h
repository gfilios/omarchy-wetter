// What only macOS can do: the item in the menu bar, its menu, files, settings.
#pragma once
#include <QObject>
#include <QRectF>
#include <QString>
class QWindow;

class Native : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool reduceMotion READ reduceMotion NOTIFY reduceMotionChanged)
    Q_PROPERTY(QString language READ language CONSTANT)
    Q_PROPERTY(QString dataPath READ dataPath CONSTANT)
public:
    explicit Native(QObject *parent = nullptr);
    ~Native() override;
    bool reduceMotion() const;
    QString language() const;   // such as de_DE
    QString dataPath() const;
    Q_INVOKABLE QString read(const QString &path) const;
    Q_INVOKABLE bool write(const QString &path, const QString &text) const;
    Q_INVOKABLE void setStatus(const QString &glyph, const QString &text, bool active, const QString &tooltip);
    // The item in the menu bar and the free part of its screen, in Qt's coordinates
    Q_INVOKABLE QRectF anchor() const;
    Q_INVOKABLE QRectF screenArea() const;
    Q_INVOKABLE void activate(QWindow *window) const;
    Q_INVOKABLE void highlight(bool on) const;
    Q_INVOKABLE void giveBackFocus() const;
signals:
    void reduceMotionChanged();
    void clicked();
    void clickedElsewhere();
    void refreshRequested();
    void previewRequested();
private:
    struct Private;
    Private *d;
};
