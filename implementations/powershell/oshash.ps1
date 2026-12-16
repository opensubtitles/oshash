# OpenSubtitles Hash (OSHash) v2.0.0 - PowerShell implementation.

param(
    [Parameter(Mandatory=$true)]
    [string]$Path
)

# Make every error end the script with a non-zero exit code
$ErrorActionPreference = 'Stop'

function LongSum([UInt64]$a, [UInt64]$b) {
    [UInt64](([Decimal]$a + $b) % ([Decimal]([UInt64]::MaxValue) + 1))
}

function StreamHash([IO.Stream]$stream) {
    $dataLength = 65536
    $hashLength = 8
    [UInt64]$lhash = 0
    [byte[]]$buffer = New-Object byte[] $hashLength
    $i = 0
    $constant = $true
    while (($i -lt ($dataLength / $hashLength)) -and ($stream.Read($buffer, 0, $hashLength) -eq $hashLength)) {
        $i++
        $word = [BitConverter]::ToUInt64($buffer, 0)
        if ($i -eq 1) { $first = $word }
        if ($word -ne $first) { $constant = $false }
        $lhash = LongSum $lhash $word
    }
    if ($i -ne ($dataLength / $hashLength)) {
        throw "Short read: could not read a full 64 KB chunk"
    }
    # One 8-byte pattern repeated: all zeros, all FF, or another fill
    if ($constant) {
        throw "Placeholder file: first or last 64 KB is one repeated pattern"
    }
    $lhash
}

function MovieHash([string]$path) {
    try {
        $stream = [IO.File]::OpenRead($path)
        if ($stream.Length -lt 131072) {
            throw "File too small: minimum is 131072 bytes"
        }
        [UInt64]$lhash = $stream.Length
        $lhash = LongSum $lhash (StreamHash $stream)
        $stream.Position = $stream.Length - 65536
        $lhash = LongSum $lhash (StreamHash $stream)
        # Both chunks summed to zero: the file has a size but no contents
        if ($lhash -eq [UInt64]$stream.Length) {
            throw "Placeholder file: has a size but no contents"
        }
        "{0:x16}" -f $lhash
    }
    finally {
        if ($stream) { $stream.Close() }
    }
}

MovieHash $Path
