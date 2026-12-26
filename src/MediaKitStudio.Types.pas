{ Shared value types for Z-MediaStudio core operations. }

unit MediaKitStudio.Types;

{$mode objfpc}{$H+}

interface

type
  TStudioOutcome = record
    Ok: Boolean;
    Summary: string;
    Detail: string;
    OutputFile: string;
    OutputBytes: Int64;
  end;

  TStudioProgressProc = procedure(APercent: Integer; const AStage: string) of object;
  TStudioLogProc = procedure(const AText: string) of object;

implementation

end.