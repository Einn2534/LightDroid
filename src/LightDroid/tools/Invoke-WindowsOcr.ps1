[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ImagePath
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Storage.FileAccessMode, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType = WindowsRuntime]
$null = [Windows.Graphics.Imaging.SoftwareBitmap, Windows.Graphics.Imaging, ContentType = WindowsRuntime]
$null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Media.Ocr.OcrResult, Windows.Foundation, ContentType = WindowsRuntime]

function Await-WinRtResult {
    param(
        [Parameter(Mandatory = $true)]$Operation,
        [Parameter(Mandatory = $true)][Type]$ResultType
    )
    $method = [System.WindowsRuntimeSystemExtensions].GetMethods() |
        Where-Object {
            $_.Name -eq 'AsTask' -and
            $_.IsGenericMethod -and
            $_.GetParameters().Count -eq 1 -and
            $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
        } |
        Select-Object -First 1
    $task = $method.MakeGenericMethod($ResultType).Invoke($null, @($Operation))
    $task.Wait()
    return $task.Result
}

$resolvedImagePath = [IO.Path]::GetFullPath($ImagePath)
if (-not (Test-Path -LiteralPath $resolvedImagePath -PathType Leaf)) {
    throw "Image not found: $resolvedImagePath"
}

$started = [Diagnostics.Stopwatch]::StartNew()
$file = Await-WinRtResult -Operation ([Windows.Storage.StorageFile]::GetFileFromPathAsync($resolvedImagePath)) -ResultType ([Windows.Storage.StorageFile])
$stream = Await-WinRtResult -Operation ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) -ResultType ([Windows.Storage.Streams.IRandomAccessStream])
try {
    $decoder = Await-WinRtResult -Operation ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) -ResultType ([Windows.Graphics.Imaging.BitmapDecoder])
    $bitmap = Await-WinRtResult -Operation ($decoder.GetSoftwareBitmapAsync()) -ResultType ([Windows.Graphics.Imaging.SoftwareBitmap])
    try {
        $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
        if ($null -eq $engine) { throw 'Windows OCR has no installed user-profile language available.' }
        $result = Await-WinRtResult -Operation ($engine.RecognizeAsync($bitmap)) -ResultType ([Windows.Media.Ocr.OcrResult])
        $started.Stop()
        [ordered]@{
            imagePath = $resolvedImagePath
            language = $engine.RecognizerLanguage.LanguageTag
            durationMilliseconds = $started.Elapsed.TotalMilliseconds
            text = $result.Text
            lineCount = @($result.Lines).Count
        } | ConvertTo-Json -Depth 5 -Compress
    }
    finally {
        $bitmap.Dispose()
    }
}
finally {
    $stream.Dispose()
}
