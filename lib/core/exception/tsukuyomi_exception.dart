import 'package:freezed_annotation/freezed_annotation.dart';

part 'tsukuyomi_exception.freezed.dart';

sealed class TsukuyomiException {}

/// 漫画源错误
@freezed
class TsukuyomiSourceException with _$TsukuyomiSourceException implements TsukuyomiException {
  /// 漫画源未安装
  const factory TsukuyomiSourceException.notInstalled(int id) = SourceNotInstalled;

  /// 漫画列表为空
  const factory TsukuyomiSourceException.mangasNotFound(String type) = SourceMangasNotFound;
}

/// 下载错误
@freezed
class TsukuyomiDownloadException with _$TsukuyomiDownloadException implements TsukuyomiException {
  /// 数据库操作失败
  const factory TsukuyomiDownloadException.databaseError(String operator) = DownloadDatabaseError;

  /// 下载目录名为空
  const factory TsukuyomiDownloadException.emptyDirectoryName() = DownloadEmptyDirectoryName;

  /// 章节图片数为零
  const factory TsukuyomiDownloadException.emptyImageList(String chapter) = DownloadEmptyImageList;

  /// 单页图片无数据
  const factory TsukuyomiDownloadException.emptyImageData(String chapter, String page) = DownloadEmptyImageData;

  /// 本地页码不匹配
  const factory TsukuyomiDownloadException.invalidPageNumbers(String chapter) = DownloadInvalidPageNumbers;

  /// 下载任务已取消
  const factory TsukuyomiDownloadException.canceled() = DownloadCanceled;
}
