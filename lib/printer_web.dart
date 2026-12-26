// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:async';

void printHtmlDoc(String htmlDoc) {
  final iframe = html.IFrameElement();
  iframe.style.position = 'fixed';
  iframe.style.right = '0';
  iframe.style.bottom = '0';
  iframe.style.width = '0';
  iframe.style.height = '0';
  iframe.style.border = '0';
  iframe.srcdoc = htmlDoc;
  html.document.body?.append(iframe);
  Future.delayed(const Duration(milliseconds: 400), () {
    final w = iframe.contentWindow as html.Window?;
    w?.print();
    Future.delayed(const Duration(seconds: 3), () => iframe.remove());
  });
}