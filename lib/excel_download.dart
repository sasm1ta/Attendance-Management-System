import 'excel_download_stub.dart'
    if (dart.library.html) 'excel_download_web.dart';

void downloadExcelFile(List<int> bytes, String fileName) {
  downloadExcelImpl(bytes, fileName);
}
