{
  OpenSubtitles Hash (OSHash) v2.0.0 - Free Pascal implementation.
}
{$mode objfpc}{$H+}
program oshash;

uses SysUtils, Classes;

const
    ChunkSize = 65536;

{ Sum the 64KB chunk at Offset as little-endian 64-bit words (wrapping). }
function SumChunk(Stream: TStream; Offset: Int64): QWord;
var
    words: array[0..ChunkSize div 8 - 1] of QWord;
    i: Integer;
begin
    Stream.Position := Offset;
    Stream.ReadBuffer(words, ChunkSize);  // raises an exception on a short read

    // Every word equals the next one: all zeros, all FF, or another fill
    if CompareByte(words[0], words[1], ChunkSize - 8) = 0 then
        raise Exception.Create('Placeholder file: first or last 64 KB is one repeated pattern');

    Result := 0;
    for i := 0 to High(words) do
        Result := Result + words[i];
end;

function ComputeHash(const FileName: string): string;
var
    Stream: TFileStream;
    hashQ: QWord;
begin
    Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
        if Stream.Size < ChunkSize * 2 then
            raise Exception.Create('File too small: minimum is 131072 bytes');

        hashQ := QWord(Stream.Size) + SumChunk(Stream, 0)
            + SumChunk(Stream, Stream.Size - ChunkSize);

        // Both chunks summed to zero: the file has a size but no contents
        if hashQ = QWord(Stream.Size) then
            raise Exception.Create('Placeholder file: has a size but no contents');

        Result := LowerCase(Format('%.16x', [hashQ]));
    finally
        Stream.Free;
    end;
end;

begin
    if ParamCount < 1 then
    begin
        WriteLn(StdErr, 'Usage: oshash <file>');
        Halt(1);
    end;
    WriteLn(ComputeHash(ParamStr(1)));
end.
