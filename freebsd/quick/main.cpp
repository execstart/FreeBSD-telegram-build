#include <QtNetwork/QNetworkAccessManager>
#include <QtSvg/QSvgRenderer>
#include <QtWidgets/QApplication>
#include <QtWidgets/QLabel>
#include <dlfcn.h>

class Window final : public QLabel {
	Q_OBJECT
public:
	using QLabel::QLabel;
signals:
	void changed();
};

int main(int argc, char *argv[]) {
	QApplication app(argc, argv);
	QNetworkAccessManager network;
	QSvgRenderer picture;
	// check-binary.py looks for this library by name, as in Telegram.
	const auto webview = dlopen("libwebkitgtk-6.0.so", RTLD_LAZY) != nullptr;
	Window window(QString("API ID set: %1, web view: %2").arg(TDESKTOP_API_ID > 0).arg(webview));
	QObject::connect(&window, &Window::changed, &app, &QApplication::quit);
	window.show();
	return app.exec();
}

#include "main.moc"
