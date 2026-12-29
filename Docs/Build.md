# 普尔查 0.6.1 安装包核对

[官网选择系统](https://shengbomax.top/puer/)　·　[GitHub 发布附件](https://github.com/shengbomax/wudengcha/releases/tag/0.6.1)　·　[本轮检查范围](Validation.md)

## Mac

适用于 Apple 芯片，macOS 14 及以上。若保存在「下载」文件夹，用终端执行以下命令。

```sh
shasum -a 256 "$HOME/Downloads/Puer-0.6.1-macOS-arm64.dmg"
```

逐位核对结果，预期为 `4a15910d4dd9302f2f3cc6ae08a82baadbf37679fb27b80ee9e2bc866f4d3cad`。

该映像包含本机临时签名的应用，未经 Apple 公证。核对完成后打开映像，将普尔查拖进「应用程序」。安装前保存当前工作。

## Windows

适用于 Windows 10 和 11 x64。若保存在「下载」文件夹，用 PowerShell 执行以下命令。

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath "$HOME\Downloads\Puer-0.6.1-Windows-x64.exe"
```

预期为 `3584c84fd1bdd5ba002549abd6ae7ebccc89b1244118ba2ca12409bf047fd8f2`。英文字母大小写不影响比较。

该安装包没有代码签名。若来源不明、文件缺失或校验值不符，请停止安装。请保留系统的安全防护。

## 已安装旧版

先备份研究项目。在应用里选择「检查更新」，按提示下载匹配系统的文件并核对版本。部分更新程序会使用兼容附件，请按实际文件名在 `SHA256SUMS.txt` 中核对。首次登录时，可以把旧项目的副本交给自己的账号，原库保留。

## 公开验证流程

当前客户端在独立构建环境生成。本仓库的 [Windows 云端验证流程](../.github/workflows/windows.yml) 只读访问发布文件。它会核对版本、文件长度、散列值和下载页面，再在单独的 Windows 云端环境安装，检查界面、语言选项和正常退出。验证流程不发布附件，不需要登录普尔查。

校验值用来检查文件是否和发布附件一致，无法证明发布者的身份。请同时检查网址和来源。
