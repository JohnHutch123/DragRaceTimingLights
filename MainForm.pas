unit MainForm;

{ Drag racing tree reaction time trainer.

  A run:
    START  -> both cars roll up to the beams. The pre-stage bulb lights when
              the front tyre breaks the pre-stage beam, the stage bulb when it
              breaks the stage beam (7 in further on).
           -> once both lanes are staged and you are holding the car (on the
              brake with an automatic, clutch in with a manual), a random wait
              (0.8 to 3.0 s)
           -> countdown:
                Pro tree:       all three ambers together, green 0.400 s later
                Sportsman tree: ambers one after another 0.500 s apart,
                                green 0.500 s after the last amber
              Those are the NHRA timings. Settings > Tree speed swaps them
              for a faster (or slower) amber time, and Start delay picks a
              quicker wait after staging.
  Handicap (bracket) racing: each car has a dial-in, the time it expects to
  run. The slower car (bigger dial-in) gets its tree first; the faster car's
  tree is held back by the difference, so if both run on their dial-in they
  reach the finish line together and the better reaction time wins.
  You launch by letting the car go: release the brake (automatic gearbox) or
  drop the clutch (manual gearbox). Never more than two pedals at once, like
  two feet.
  Reaction time = release time - time the green is due.
  0.000 is a perfect light; anything below zero is a red light.

  Pedals are on-screen pads used with several fingers at once:
    BRAKE    always. Hold to stop, ease off to creep (manual staging).
    CLUTCH   with a manual gearbox. Hold it in whenever the car is stopped:
             on the brake with the clutch out the engine stalls. Once staged
             with the clutch in, the brake can come off so the right foot can
             go to the throttle; dropping the clutch is the launch. Dropping
             it with the brake on or no throttle stalls.
    THROTTLE with manual throttle. Hold for full revs (the pad shows the
             rpm); launching without it bogs an automatic.
  Without multi-touch (a mouse on Windows) only the brake is used. On Windows
  the space bar is also the brake.

  Foot sensors (Settings > Pedal input): pressure pads in the driver's shoes
  or on the car's pedals, read by a small board that acts as a USB (or
  Bluetooth) keyboard. B = brake, T = throttle, C = clutch: the key is held
  down while the foot presses. With foot sensors the full clutch / brake /
  throttle set works even without multi-touch, and the pads on screen only
  show what the feet are doing. Board code and wiring: docs/Pedal-sensors.md.

  Rolling right through the stage beam is "too far forward" and ends the run.

  After the launch both cars run down the track. CarSim.pas works out each
  car's run from its power, weight, gearing and tyres, the track surface and
  (for your car) the throttle pad. The first car to the finish line wins:
  reaction time + elapsed time. A red light loses. The car, race length
  (1/8 mile, 1000 ft, 1/4 mile), track (prepped, dry street, wet) and units
  are on the Settings screen; the Car screen picks a preset and changes it.
  The computer car in the other lane drives the same car as you. }

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Math,
  System.Diagnostics, System.Generics.Collections, System.IOUtils,
  System.IniFiles, System.DateUtils,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Objects, FMX.StdCtrls,
  FMX.Layouts, FMX.Controls.Presentation, FMX.Edit, FMX.Platform,
  CarSim;

const
  ProAmberMs: Double = 400.0;   // NHRA Pro tree: ambers to green
  SportAmberMs: Double = 500.0; // NHRA Sportsman tree: gap between each amber and green
  // Settings > Tree speed. 0 = the NHRA time for the tree in use (above),
  // anything else is the amber time in ms for either tree.
  TreeSpeedsMs: array[0..8] of Integer = (0, 500, 450, 400, 350, 300, 250, 200, 150);
  // Settings > Start delay: random wait after both lanes are staged
  StartDelayNames: array[0..1] of string = ('Normal 0.8-3.0 s', 'Quick 0.3-1.2 s');
  StartDelayMinMs: array[0..1] of Integer = (800, 300);
  StartDelayRandMs: array[0..1] of Integer = (2200, 900);
  // dial-ins in hundredths of a second
  MinDialIn = 200;   // 2.00 s
  MaxDialIn = 9999;  // 99.99 s
  DefaultYourDial = 1250;
  DefaultOtherDial = 1180;
  MaxHistory = 2000;        // runs kept in the history file, oldest dropped
  SetRowH = 46;             // Settings and Car screens: height of one row
  DoneGap = 24;             // extra space above the Done buttons

  // engine, for the rev bar and stalling (manual gearbox)
  IdleRpm: Double = 900.0;
  RevUpRate: Double = 14000.0;    // rpm per second, throttle held
  RevDownRate: Double = 9000.0;   // rpm per second, throttle off
  StallGraceMs = 500;             // brake on, clutch out this long = stall

  // Staging geometry in inches, measured from the pre-stage beam to the
  // leading edge of the front tyre. Positive is forward.
  StageBeamIn: Double = 7.0;    // stage beam is 7 in past the pre-stage beam
  PreStageOffIn: Double = 11.0; // deep staging: pre-stage bulb goes out
  TooFarIn: Double = 16.0;      // tyre has rolled right through the stage beam
  AutoStageIn: Double = 8.5;    // where auto staging stops (shallow stage)
  CarStartIn: Double = -40.0;

type
  TTreeMode = (tmPro, tmSportsman);
  TStageMode = (smAuto, smManual);
  TTransMode = (trAuto, trManual);
  TThrottleMode = (thAuto, thManual);
  TTreePhase = (tpIdle, tpStaging, tpWaiting, tpCountdown, tpGreen);
  TPedal = (pdClutch, pdBrake, pdThrottle);
  TPedals = set of TPedal;
  TPedalInput = (piScreen, piSensors);
  // the order they appear on the Settings screen (the dial-in boxes come
  // straight after Handicap)
  // Reaction time: the run ends at the launch. Elapsed time: race to the line.
  TRunMode = (rmReaction, rmElapsed);
  TSetting = (stTree, stSpeed, stDelay, stLane, stStaging, stPedalInput,
    stTrans, stThrottle, stRunMode, stCar, stLength, stSurface, stUnits, stHandicap);
  // Settings screen tabs
  TSettingTab = (tbTree, tbRace, tbPedals);
  TOutcome = (ocNone, ocWin, ocLoss, ocTie);
  // what the Car screen's - / + buttons change
  TCarField = (cfPreset, cfPower, cfWeight, cfGears, cfFinal, cfShift, cfLaunch);
  // and its tap-to-change buttons
  TCarCycle = (ccDrive, ccEngine, ccTyres);
  // how a run ended early, for the history
  TEarlyEnd = (eeStopped, eeTooFar, eeStalled);

  TRunResult = record
    ReactionMs: Double;
    Foul: Boolean;
    BeforeTree: Boolean;   // left before the countdown had even started
    Bogged: Boolean;       // launched with the throttle closed
    Mode: TTreeMode;
    Finished: Boolean;     // reached the finish line
    ET: Double;            // s
    TrapSpeed: Double;     // m/s
    OppReactionMs: Double;
    OppET: Double;
    Outcome: TOutcome;
    Handicap: Boolean;     // a handicap (dial-in) race
    BrokeOut: Boolean;     // handicap: ran quicker than the dial-in
    RunMode: TRunMode;     // reaction time only, or a race to the line
    Launched: Boolean;     // you left: ReactionMs is a real reaction time
    Stopped: Boolean;      // Stop (or Start) pressed before the run ended
    TooFar: Boolean;       // rolled through the stage beam (a red light)
    Stalled: Boolean;      // manual gearbox stall
    When: TDateTime;       // local date and time of the run
    RaceLength: TRaceLength;
    Slip: string;          // the time slip, see BuildSlip ('' = none)
    SlipKept: Boolean;     // Save pressed on the slip: kept in the history file
  end;

  TCar = record
    Pos: Double;           // inches, see the geometry constants above
    Launched: Boolean;
    RollAtMs: Double;      // opponent only: when it starts rolling in
    LaunchAtMs: Double;    // opponent only: when it will leave
    LaunchPos: Double;     // where it was when it left, inches
    RunStartMs: Double;    // when it left
  end;

  // A plain coloured button. The stock FMX button style looks greyed out
  // (disabled) on Android against the dark background, so the app draws its
  // own: a rounded rectangle with a centred white label, darker while pressed.
  // It looks the same on every platform and never takes keyboard focus.
  TTapButton = class(TRectangle)
  private
    FLabel: TLabel;
    FColor: TAlphaColor;
    FDown: Boolean;
    function GetText: string;
    procedure SetText(const Value: string);
    procedure SetColor(const Value: TAlphaColor);
    procedure UpdateFill;
  protected
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState;
      X, Y: Single); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState;
      X, Y: Single); override;
    procedure DoMouseLeave; override;
  public
    constructor Create(AOwner: TComponent); override;
    property Text: string read GetText write SetText;
    property Color: TAlphaColor read FColor write SetColor;
  end;

  TfrmMain = class(TForm)
    layTop: TLayout;
    lblReaction: TLabel;
    lblVerdict: TLabel;
    lblStats: TLabel;
    layMiddle: TLayout;
    pbTree: TPaintBox;
    rectHistory: TRectangle;
    lblHistoryTitle: TLabel;
    lblHistory: TLabel;
    layPedals: TLayout;
    lblHint: TLabel;
    layPads: TLayout;
    layButtons: TLayout;
    tmrTree: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FitDesktopWindow;
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; var KeyChar: WideChar;
      Shift: TShiftState);
    procedure FormKeyUp(Sender: TObject; var Key: Word; var KeyChar: WideChar;
      Shift: TShiftState);
    procedure FormTouch(Sender: TObject; const Touches: TTouches;
      const Action: TTouchAction);
    procedure pbTreePaint(Sender: TObject; Canvas: TCanvas);
    procedure tmrTreeTimer(Sender: TObject);
    procedure btnStartClick(Sender: TObject);
    procedure btnStopClick(Sender: TObject);
    procedure btnClearClick(Sender: TObject);
    procedure btnSettingsClick(Sender: TObject);
    procedure layButtonsResize(Sender: TObject);
    procedure layPadsResize(Sender: TObject);
  private
    FWatch: TStopwatch;
    FLastTickMs: Double;
    FTreeMode: TTreeMode;
    FStageMode: TStageMode;
    FTransMode: TTransMode;
    FThrottleMode: TThrottleMode;
    FUserLane: Integer;          // 0 = left, 1 = right
    FTreeSpeed: Integer;         // index into TreeSpeedsMs
    FStartDelay: Integer;        // index into StartDelayNames
    FHandicap: Boolean;          // dial-in (bracket) racing
    FYourDial: Integer;          // dial-ins, hundredths of a second
    FOtherDial: Integer;
    FMultiTouch: Boolean;        // false: brake only (unless foot sensors)
    FPedalInput: TPedalInput;    // on-screen pads or foot sensors (B/T/C keys)
    FSensorSeen: Boolean;        // a foot sensor key has arrived since start
    FPhase: TTreePhase;
    FRunning: Boolean;
    FCountdownMs: Double;        // when the first tree starts
    FLaneStartMs: array[0..1] of Double; // when each lane's first amber lights
    FCars: array[0..1] of TCar;  // indexed by lane
    FRedLit: Boolean;            // red bulb in the user's lane
    FUserLaunched: Boolean;
    FBogged: Boolean;
    FRpm: Double;                // engine speed shown on the throttle pad
    FStallSinceMs: Double;       // manual gearbox: brake on, clutch out since
    FRevFill: TRectangle;        // rev bar inside the throttle pad
    FRevTimer: TTimer;           // runs the rev bar all the time, not just
    FRevLastMs: Double;          //   while the tree timer is going
    FEngineOn: Boolean;          // false after a stall until the next run
    FResults: TList<TRunResult>;

    // pedals
    FPads: array[TPedal] of TRectangle;
    FPadLabels: array[TPedal] of TLabel;
    FPressed: TPedals;           // what the car sees
    FTouchPedals: TPedals;       // from multi-touch
    FMousePedals: TPedals;       // from the mouse (or the primary finger)
    FKeyPedals: TPedals;         // from the keyboard
    FTouchSeen: Boolean;         // real touch events arrive: ignore the mouse
    FPendingUp: Boolean;         // one of several fingers lifted, see FormTouch
    FPendingUpMs: Double;
    FPendingUnder: TPedals;      // pedals under the fingers listed at that lift

    // buttons (made in code, see TTapButton)
    btnSettings: TTapButton;
    btnStart: TTapButton;
    btnStop: TTapButton;
    btnClear: TTapButton;

    // settings screen
    FSettingsPanel: TRectangle;
    FSettingButtons: array[TSetting] of TTapButton;
    FSettingTab: TSettingTab;
    FTabRow: TLayout;
    FTabButtons: array[TSettingTab] of TTapButton;
    FSettingsBox: TLayout;
    FSettingsDone: TTapButton;
    FSettingsLaying: Boolean;    // LayoutSettings is running
    FDialRow: TLayout;
    FDialLabels: array[0..1] of TLabel;
    FDialEdits: array[0..1] of TEdit; // 0 = you, 1 = other lane
    FDialRange: TLabel;          // allowed dial-in range, under the boxes
    FHideHowTo: Boolean;         // "Don't show again" ticked on the how-to card
    FFiltering: Boolean;         // NumEditTracking is cleaning a box

    // the car and the race
    FCar: TCarSpec;              // the car both lanes drive
    FCarPreset: Integer;         // the preset it started from
    FRaceLength: TRaceLength;
    FSurface: TSurface;
    FImperial: Boolean;          // hp, lb, mph instead of kW, kg, km/h
    FRuns: array[0..1] of TCarRun; // each lane's run down the track
    FResultIdx: Integer;         // FResults entry of this run, -1 for none
    FRaceDone: Boolean;
    FRunMode: TRunMode;          // Settings > Race > Mode
    FWinLane: Integer;           // -1 none yet, 0 / 1 the lane, 2 a tie

    // car screen
    FCarPanel: TRectangle;
    FCarValues: array[TCarField] of TLabel;
    FCarEdits: array[TCarField] of TEdit; // type a value (nil for the preset)
    FCarUpdating: Boolean;       // UpdateCarTexts is filling in the boxes
    FCarHost: TLayout;
    FCarScroll: TVertScrollBox;
    FCarBox: TLayout;
    FCarCycles: array[TCarCycle] of TTapButton;
    FCarEstimate: TLabel;
    FRepeatTimer: TTimer;        // - / + held down: keep changing
    FRepeatTag: Integer;

    // time slip
    FSlipPanel: TRectangle;
    FSlipBox: TRectangle;
    FSlipRows: TLayout;          // rebuilt for each slip
    FSlipSave: TTapButton;
    FSlipIdx: Integer;           // FResults entry the slip shows

    // history: the latest runs on the main screen, ALL opens every run
    FHistoryList: TLayout;
    FHistoryFit: Integer;        // runs that fit in the box
    FAllButton: TTapButton;
    FAllPanel: TRectangle;
    FAllTitle: TLabel;
    FAllScroll: TVertScrollBox;
    FAllList: TLayout;

    // message / confirmation box
    FDialogPanel: TRectangle;
    FDialogBox: TRectangle;
    FDialogTitle: TLabel;
    FDialogText: TLabel;
    FDialogOk: TTapButton;
    FDialogCancel: TTapButton;
    FDialogAction: TProc;        // run when OK is pressed
    FDialogCheck: TCheckBox;     // "Don't show again" (how-to card only)

    // on-screen keyboard: panels are padded so the boxes stay in view
    FKeyboardH: Single;
    FKbTimer: TTimer;

    // Android system bars (status bar, navigation bar), see ApplySystemInsets
    FInsetTimer: TTimer;
    FInsetTries: Integer;

    function NowMs: Double;
    function AmberGapMs: Double;
    function TreeLengthMs: Double;
    function GreenDueMs(Lane: Integer): Double;
    function LastGreenMs: Double;
    function HandicapDelayMs(Lane: Integer): Double;
    function OppLane: Integer;
    function PreStageLit(Lane: Integer): Boolean;
    function StageLit(Lane: Integer): Boolean;
    function AmberLit(Lane, Index: Integer; T: Double): Boolean;
    function GreenLit(Lane: Integer; T: Double): Boolean;
    function EffTrans: TTransMode;
    function EffThrottle: TThrottleMode;
    function AllPedals: Boolean;
    function KeyPedal(Key: Word; KeyChar: WideChar; out P: TPedal): Boolean;
    function PedalUsed(P: TPedal): Boolean;
    function CarHeld(const S: TPedals): Boolean;
    function CarReady(const S: TPedals): Boolean;
    function ThrottleOpen: Boolean;
    function PedalsAt(const Touches: TTouches): TPedals;
    procedure StyleLabel(L: TLabel; Size: Single; Color: TAlphaColor;
      Bold: Boolean; Align: TTextAlign);
    procedure ApplyLook;
    function MakeButton(AParent: TFmxObject; const AText: string;
      AColor: TAlphaColor; AOnClick: TNotifyEvent): TTapButton;
    procedure CreateButtons;
    procedure CreatePads;
    procedure CreateSettingsPanel;
    procedure SettingButtonClick(Sender: TObject);
    procedure SettingTabClick(Sender: TObject);
    procedure ShowSettingTab(Tab: TSettingTab);
    procedure TabRowResize(Sender: TObject);
    procedure GearPaint(Sender: TObject; Canvas: TCanvas);
    procedure FitPanels;
    procedure SettingsDoneClick(Sender: TObject);
    procedure SettingsBoxResize(Sender: TObject);
    procedure LayoutSettings;
    procedure UpdateSettingsTexts;
    function CarTitle: string;
    function PowerText(KW: Double): string;
    function WeightText(Kg: Double): string;
    function SpeedText(Ms: Double): string;
    procedure CreateCarPanel;
    procedure UpdateCarTexts;
    procedure ChangeCarField(F: TCarField; Dir: Integer);
    procedure CarStepDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure CarStepUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure CarStepLeave(Sender: TObject);
    procedure RepeatTimerTick(Sender: TObject);
    procedure CarCycleClick(Sender: TObject);
    procedure CarDoneClick(Sender: TObject);
    procedure CarHostResize(Sender: TObject);
    procedure CarCycleRowResize(Sender: TObject);
    function CarFieldText(F: TCarField): string;
    function ApplyCarText(F: TCarField; const S: string): Boolean;
    procedure ReadCarEdits;
    procedure CarEditChange(Sender: TObject);
    procedure EditEnter(Sender: TObject);
    function MakeNumEdit(AParent: TFmxObject; Decimal: Boolean): TEdit;
    procedure NumEditTracking(Sender: TObject);
    procedure NumEditKeyDown(Sender: TObject; var Key: Word;
      var KeyChar: WideChar; Shift: TShiftState);
    procedure CleanNumEdit(E: TEdit);
    procedure ShowHowTo;
    procedure HowToCheckChange(Sender: TObject);
    procedure FormVKShown(Sender: TObject; KeyboardVisible: Boolean;
      const Bounds: TRect);
    procedure FormVKHidden(Sender: TObject; KeyboardVisible: Boolean;
      const Bounds: TRect);
    procedure KbTimerTick(Sender: TObject);
    procedure ScrollFocusedIntoView;
    procedure CreateSlipPanel;
    function BuildSlip(const R: TRunResult; const Verdict: string;
      VerdictColor: TAlphaColor): string;
    procedure ShowSlip(Index: Integer);
    procedure UpdateSlipSave;
    procedure SlipBtnRowResize(Sender: TObject);
    procedure SlipSaveClick(Sender: TObject);
    procedure SlipDoneClick(Sender: TObject);
    procedure CreateHistoryBox;
    procedure HistoryListResize(Sender: TObject);
    procedure RefreshHistoryBox;
    function RTText(const R: TRunResult): string;
    function ETText(Index: Integer): string;
    function OutcomeText(Index: Integer): string;
    procedure MakeRunRow(AParent: TFmxObject; Index: Integer; Y, H: Single;
      Full: Boolean);
    procedure RunRowClick(Sender: TObject);
    procedure OpenRun(Index: Integer);
    procedure CreateAllPanel;
    procedure RefreshAllList;
    procedure AllButtonClick(Sender: TObject);
    procedure AllDoneClick(Sender: TObject);
    procedure CreateDialogPanel;
    procedure ShowDialog(const Title, Text, OkText, CancelText: string;
      OkColor: TAlphaColor; const Action: TProc);
    procedure DialogRowResize(Sender: TObject);
    procedure DialogOkClick(Sender: TObject);
    procedure DialogCancelClick(Sender: TObject);
    function OverlayOpen: Boolean;
    procedure LoadHistory;
    procedure SaveHistory;
    procedure RecordEarlyEnd(How: TEarlyEnd);
    procedure FinishRace;
    function TreeSpeedText: string;
    procedure ReadDialEdits;
    procedure PadMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure PadMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure PadMouseLeave(Sender: TObject);
    procedure PedalsChanged(T: Double);
    procedure UpdatePads;
    procedure LoadSettings;
    procedure SaveSettings;
    procedure ResetTree;
    procedure StartRun;
    procedure StopRun(const Msg: string);
    procedure MoveCars(T, Dt: Double);
    procedure Launch(ReleaseMs: Double);
    procedure Stall(const Why: string);
    procedure UpdateRevs(Dt: Double);
    procedure RevTimerTick(Sender: TObject);
    procedure ShowResult(const R: TRunResult);
    procedure SetVerdict(const Text: string; Color: TAlphaColor);
    procedure UpdateHint;
    procedure UpdateStats;
    procedure ApplySystemInsets;
    procedure InsetTimerTick(Sender: TObject);
    procedure FormResized(Sender: TObject);
  end;

var
  frmMain: TfrmMain;

implementation

{$IFDEF ANDROID}
uses
  Androidapi.JNIBridge, Androidapi.JNI.JavaTypes,
  Androidapi.JNI.GraphicsContentViewText, Androidapi.Helpers;
{$ENDIF}

{$R *.fmx}

{$IFDEF ANDROID}
// Just the few Java methods needed to read the system bar sizes. Declared
// here so they don't depend on which Android API level Delphi's own
// headers cover. getRootWindowInsets is API 23+, the app's minimum is 24.
type
  JDTWindowInsetsClass = interface(JObjectClass)
    ['{6B0C2D7E-3F4A-4E8B-9C21-5A7D8E9F0B13}']
  end;

  [JavaSignature('android/view/WindowInsets')]
  JDTWindowInsets = interface(JObject)
    ['{8E2F4A61-7B3C-4D9E-A1F5-2C6B8D0E4F27}']
    function getSystemWindowInsetTop: Integer; cdecl;
    function getSystemWindowInsetBottom: Integer; cdecl;
  end;
  TJDTWindowInsets = class(TJavaGenericImport<JDTWindowInsetsClass, JDTWindowInsets>) end;

  JDTViewClass = interface(JObjectClass)
    ['{3A9D5E72-1C4B-4F6A-B8E3-7D2F0A5C9E41}']
  end;

  [JavaSignature('android/view/View')]
  JDTView = interface(JObject)
    ['{C47E1B95-2D8A-4E3F-9B6C-0F5A3D7E8B62}']
    function getRootWindowInsets: JDTWindowInsets; cdecl;
    function getHeight: Integer; cdecl;
  end;
  TJDTView = class(TJavaGenericImport<JDTViewClass, JDTView>) end;
{$ENDIF}

const
  clrBackground = TAlphaColor($FF121212);
  clrPanel      = TAlphaColor($FF1E1E1E);
  clrHousing    = TAlphaColor($FF262626);
  clrRim        = TAlphaColor($FF050505);
  clrTrack      = TAlphaColor($FF3A3A3A);
  clrStage      = TAlphaColor($FFFFF4C8);
  clrAmber      = TAlphaColor($FFFFB000);
  clrGreen      = TAlphaColor($FF19FF4A);
  clrRed        = TAlphaColor($FFFF2424);
  clrYou        = TAlphaColor($FF3DA5FF);
  clrOpponent   = TAlphaColor($FFB0B0B0);
  clrText       = TAlphaColor($FFF0F0F0);
  clrSubtle     = TAlphaColor($FF9A9A9A);
  clrPadIdle    = TAlphaColor($FF2C2C2C);

  // button colours
  clrBtnStart    = TAlphaColor($FF2E7D32); // green
  clrBtnStop     = TAlphaColor($FFC62828); // red
  clrBtnClear    = TAlphaColor($FF546E7A); // slate
  clrBtnSettings = TAlphaColor($FF1565C0); // blue
  clrBtnOption   = TAlphaColor($FF37474F); // settings rows

  PedalColors: array[TPedal] of TAlphaColor =
    (TAlphaColor($FF3D7BFF), TAlphaColor($FFE53935), TAlphaColor($FF2EBD4E));
  PedalNames: array[TPedal] of string = ('CLUTCH', 'BRAKE', 'THROTTLE');

  LaneNames: array[0..1] of string = ('Left', 'Right');
  TreeNames: array[TTreeMode] of string = ('Pro', 'Sportsman');
  StageNames: array[TStageMode] of string = ('Auto', 'Manual');
  TransNames: array[TTransMode] of string = ('Auto', 'Manual');
  ThrottleNames: array[TThrottleMode] of string = ('Auto', 'Manual');
  PedalInputNames: array[TPedalInput] of string = ('On-screen pads', 'Foot sensors');
  SettingTabNames: array[TSettingTab] of string = ('Tree', 'Race', 'Pedals');
  SettingTabOf: array[TSetting] of TSettingTab = (
    tbTree, tbTree, tbTree, tbTree, tbTree,  // tree, speed, delay, lane, staging
    tbPedals, tbPedals, tbPedals,            // pedal input, trans, throttle
    tbRace,                                  // run mode
    tbRace, tbRace, tbRace, tbRace, tbRace); // car, length, surface, units, handicap
  RunModeNames: array[TRunMode] of string = ('Reaction time', 'Elapsed time');

{$IFDEF MSWINDOWS}
const
  SM_MAXIMUMTOUCHES = 95;

function GetSystemMetrics(nIndex: Integer): Integer; stdcall;
  external 'user32.dll' name 'GetSystemMetrics';
{$ENDIF}

function HasMultiTouch: Boolean;
begin
{$IF DEFINED(ANDROID) or DEFINED(IOS)}
  Result := True;
{$ELSEIF DEFINED(MSWINDOWS)}
  // a touch screen that reports two or more touch points
  Result := GetSystemMetrics(SM_MAXIMUMTOUCHES) >= 2;
{$ELSE}
  Result := False;
{$ENDIF}
end;

function FormatSecs(Ms: Double): string;
begin
  Result := Format('%.3f', [Ms / 1000], TFormatSettings.Invariant);
end;

function FormatET(S: Double): string;
begin
  Result := Format('%.3f', [S], TFormatSettings.Invariant);
end;

function IniFloat(Ini: TMemIniFile; const Section, Key: string;
  Def: Double): Double;
begin
  // always with a full stop, whatever the phone's language
  Result := StrToFloatDef(Ini.ReadString(Section, Key, ''), Def,
    TFormatSettings.Invariant);
end;

procedure IniWriteFloat(Ini: TMemIniFile; const Section, Key: string;
  Value: Double);
begin
  Ini.WriteString(Section, Key, FloatToStr(Value, TFormatSettings.Invariant));
end;

function FormatDial(Hundredths: Integer): string;
begin
  Result := Format('%.2f', [Hundredths / 100], TFormatSettings.Invariant);
end;

function ParseDial(const S: string; Default: Integer): Integer;
var
  V: Double;
begin
  // accepts 12.5, 12.50 or 12,50
  if TryStrToFloat(StringReplace(Trim(S), ',', '.', [rfReplaceAll]), V,
    TFormatSettings.Invariant) then
    Result := EnsureRange(Round(V * 100), MinDialIn, MaxDialIn)
  else
    Result := Default;
end;

function DimColor(C: TAlphaColor; F: Single): TAlphaColor;
var
  R: TAlphaColorRec;
begin
  R := TAlphaColorRec(C);
  R.R := Round(R.R * F);
  R.G := Round(R.G * F);
  R.B := Round(R.B * F);
  Result := R.Color;
end;

function AppDataFile(const Name: string): string;
var
  Dir: string;
begin
  // Windows: %APPDATA%\DragTree. Phones: the app's private documents folder.
  // TPath is qualified because FMX.Objects also declares a TPath (a shape).
{$IFDEF MSWINDOWS}
  Dir := System.IOUtils.TPath.Combine(System.IOUtils.TPath.GetHomePath, 'DragTree');
{$ELSE}
  Dir := System.IOUtils.TPath.GetDocumentsPath;
{$ENDIF}
  Result := '';
  if (Dir <> '') and ForceDirectories(Dir) then
    Result := System.IOUtils.TPath.Combine(Dir, Name);
end;

function SettingsFile: string;
begin
  Result := AppDataFile('DragTree.ini');
end;

function HistoryFile: string;
begin
  // every run, kept between app starts until Clear is pressed
  Result := AppDataFile('DragTree-history.txt');
end;

const
  HistoryHeader = 'DragTreeHistory';

function FloatStr(V: Double): string;
begin
  Result := FloatToStr(V, TFormatSettings.Invariant);
end;

function SlipCell(const S: string): string;
begin
  // the slip is stored as text: | between rows, ^ between cells, and the
  // history file uses tabs between fields, so none of those in a cell
  Result := StringReplace(S, '|', '/', [rfReplaceAll]);
  Result := StringReplace(Result, '^', ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #9, ' ', [rfReplaceAll]);
end;

{ One run per line, tab separated:
    date time, run mode, tree, race length, flags, reaction ms, ET, trap
    speed, other lane's reaction ms, other lane's ET, outcome, time slip.
  Flags is a letter for each thing that is true (see EncodeRun), so more can
  be added later without breaking old files. }
function EncodeRun(const R: TRunResult): string;
var
  Flags, Slip: string;

  procedure Flag(IsOn: Boolean; Letter: Char);
  begin
    if IsOn then
      Flags := Flags + Letter;
  end;

begin
  Flags := '';
  Flag(R.Launched, 'L');
  Flag(R.Foul, 'F');
  Flag(R.BeforeTree, 'B');
  Flag(R.Bogged, 'G');
  Flag(R.Finished, 'N');
  Flag(R.Handicap, 'H');
  Flag(R.BrokeOut, 'O');
  Flag(R.Stopped, 'S');
  Flag(R.TooFar, 'X');
  Flag(R.Stalled, 'Z');
  Flag(R.SlipKept and (R.Slip <> ''), 'K');
  // only a slip you saved is kept
  if R.SlipKept then
    Slip := R.Slip
  else
    Slip := '';
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', R.When, TFormatSettings.Invariant)
    + #9 + IntToStr(Ord(R.RunMode))
    + #9 + IntToStr(Ord(R.Mode))
    + #9 + IntToStr(Ord(R.RaceLength))
    + #9 + Flags
    + #9 + FloatStr(R.ReactionMs)
    + #9 + FloatStr(R.ET)
    + #9 + FloatStr(R.TrapSpeed)
    + #9 + FloatStr(R.OppReactionMs)
    + #9 + FloatStr(R.OppET)
    + #9 + IntToStr(Ord(R.Outcome))
    + #9 + Slip;
end;

function ParseStamp(const S: string; out D: TDateTime): Boolean;
var
  Y, Mo, Dd, H, Mi, Se: Integer;
begin
  // yyyy-mm-dd hh:nn:ss
  Result := (Length(S) >= 19)
    and TryStrToInt(Copy(S, 1, 4), Y) and TryStrToInt(Copy(S, 6, 2), Mo)
    and TryStrToInt(Copy(S, 9, 2), Dd) and TryStrToInt(Copy(S, 12, 2), H)
    and TryStrToInt(Copy(S, 15, 2), Mi) and TryStrToInt(Copy(S, 18, 2), Se);
  if Result then
    Result := TryEncodeDateTime(Y, Mo, Dd, H, Mi, Se, 0, D);
end;

function DecodeRun(const Line: string; out R: TRunResult): Boolean;
var
  P: TArray<string>;

  function Num(I: Integer): Double;
  begin
    Result := StrToFloatDef(P[I], 0, TFormatSettings.Invariant);
  end;

  function Has(Letter: Char): Boolean;
  begin
    Result := Pos(Letter, P[4]) > 0;
  end;

begin
  R := Default(TRunResult);
  Result := False;
  P := Line.Split([#9]);
  if Length(P) < 11 then
    Exit;
  SetLength(P, 12); // an empty slip may have been dropped
  if not ParseStamp(P[0], R.When) then
    Exit;
  R.RunMode := TRunMode(EnsureRange(StrToIntDef(P[1], Ord(rmElapsed)),
    Ord(Low(TRunMode)), Ord(High(TRunMode))));
  R.Mode := TTreeMode(EnsureRange(StrToIntDef(P[2], Ord(tmSportsman)),
    Ord(Low(TTreeMode)), Ord(High(TTreeMode))));
  R.RaceLength := TRaceLength(EnsureRange(StrToIntDef(P[3], Ord(rlQuarter)),
    Ord(Low(TRaceLength)), Ord(High(TRaceLength))));
  R.Launched := Has('L');
  R.Foul := Has('F');
  R.BeforeTree := Has('B');
  R.Bogged := Has('G');
  R.Finished := Has('N');
  R.Handicap := Has('H');
  R.BrokeOut := Has('O');
  R.Stopped := Has('S');
  R.TooFar := Has('X');
  R.Stalled := Has('Z');
  R.SlipKept := Has('K');
  R.ReactionMs := Num(5);
  R.ET := Num(6);
  R.TrapSpeed := Num(7);
  R.OppReactionMs := Num(8);
  R.OppET := Num(9);
  R.Outcome := TOutcome(EnsureRange(StrToIntDef(P[10], 0),
    Ord(Low(TOutcome)), Ord(High(TOutcome))));
  if R.SlipKept then
    R.Slip := P[11];
  if R.Slip = '' then
    R.SlipKept := False;
  Result := True;
end;

{ TTapButton }

function Darker(C: TAlphaColor): TAlphaColor;
var
  R: TAlphaColorRec;
begin
  R := TAlphaColorRec(C);
  R.R := R.R * 7 div 10;
  R.G := R.G * 7 div 10;
  R.B := R.B * 7 div 10;
  Result := TAlphaColor(R);
end;

constructor TTapButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  XRadius := 10;
  YRadius := 10;
  Stroke.Kind := TBrushKind.None;
  Fill.Kind := TBrushKind.Solid;
  HitTest := True;
  FColor := TAlphaColor($FF555555);
  UpdateFill;

  FLabel := TLabel.Create(Self);
  FLabel.Parent := Self;
  FLabel.Stored := False;
  FLabel.Align := TAlignLayout.Client;
  FLabel.Margins.Left := 4;
  FLabel.Margins.Right := 4;
  FLabel.HitTest := False;
  FLabel.WordWrap := True;
  FLabel.StyledSettings := FLabel.StyledSettings - [TStyledSetting.Size,
    TStyledSetting.FontColor, TStyledSetting.Style];
  FLabel.TextSettings.Font.Size := 15;
  FLabel.TextSettings.Font.Style := [TFontStyle.fsBold];
  FLabel.TextSettings.FontColor := TAlphaColors.White;
  FLabel.TextSettings.HorzAlign := TTextAlign.Center;
  FLabel.TextSettings.VertAlign := TTextAlign.Center;
end;

function TTapButton.GetText: string;
begin
  Result := FLabel.Text;
end;

procedure TTapButton.SetText(const Value: string);
begin
  FLabel.Text := Value;
end;

procedure TTapButton.SetColor(const Value: TAlphaColor);
begin
  FColor := Value;
  UpdateFill;
end;

procedure TTapButton.UpdateFill;
begin
  if FDown then
    Fill.Color := Darker(FColor)
  else
    Fill.Color := FColor;
end;

procedure TTapButton.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Single);
begin
  FDown := True;
  UpdateFill;
  inherited;
end;

procedure TTapButton.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Single);
begin
  FDown := False;
  UpdateFill;
  inherited; // fires OnClick
end;

procedure TTapButton.DoMouseLeave;
begin
  FDown := False;
  UpdateFill;
  inherited;
end;

{ TfrmMain }

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  Randomize;
  FResults := TList<TRunResult>.Create;
  FRuns[0] := TCarRun.Create;
  FRuns[1] := TCarRun.Create;
  FResultIdx := -1;
  FSlipIdx := -1;
  FWinLane := -1;
  FWatch := TStopwatch.StartNew;
  FMultiTouch := HasMultiTouch;
  FitDesktopWindow;
  LoadSettings;
  LoadHistory;
  CreateButtons;
  ApplyLook;
  CreateHistoryBox;
  CreatePads;
  FEngineOn := True;
  FRevLastMs := NowMs;
  FRevTimer := TTimer.Create(Self);
  FRevTimer.Interval := 30;
  FRevTimer.OnTimer := RevTimerTick;
  FRevTimer.Enabled := True;
  CreateSettingsPanel;
  CreateCarPanel;
  CreateAllPanel;
  CreateSlipPanel;
  CreateDialogPanel;
  FitPanels;
  // on-screen keyboard (typing a dial-in or a car value)
  FKbTimer := TTimer.Create(Self);
  FKbTimer.Enabled := False;
  FKbTimer.Interval := 150;
  FKbTimer.OnTimer := KbTimerTick;
  OnVirtualKeyboardShown := FormVKShown;
  OnVirtualKeyboardHidden := FormVKHidden;
  FRepeatTimer := TTimer.Create(Self);
  FRepeatTimer.Enabled := False;
  FRepeatTimer.OnTimer := RepeatTimerTick;
  ResetTree;
  UpdateStats;
  // first run: a short how-to, until "Don't show again" is ticked
  if not FHideHowTo then
    ShowHowTo;
{$IFDEF ANDROID}
  // The window isn't on screen yet, so the bar sizes aren't known. Try a
  // few times shortly after start, and again whenever the form resizes
  // (rotation, switching between gesture and 3-button navigation).
  OnResize := FormResized;
  FInsetTimer := TTimer.Create(Self);
  FInsetTimer.Interval := 150;
  FInsetTimer.OnTimer := InsetTimerTick;
  FInsetTimer.Enabled := True;
{$ENDIF}
end;

procedure TfrmMain.InsetTimerTick(Sender: TObject);
begin
  ApplySystemInsets;
  Inc(FInsetTries);
  if FInsetTries >= 20 then // about 3 seconds
    FInsetTimer.Enabled := False;
end;

procedure TfrmMain.FormResized(Sender: TObject);
begin
  ApplySystemInsets;
end;

procedure TfrmMain.ApplySystemInsets;
{$IFDEF ANDROID}
var
  Decor: JDTView;
  Insets: JDTWindowInsets;
  ScreenSvc: IFMXScreenService;
  Scale, DecorH, FormH, Gap, TopIn, BotIn, Covered, PadTop, PadBot: Single;
{$ENDIF}
begin
{$IFDEF ANDROID}
  // Android 15+ with targetSdk 35 or more always draws the app edge to edge:
  // the app runs under the status bar and the navigation bar. Pad the form
  // by however much of those bars actually lie over it. Delphi may already
  // keep the form below the status bar, so work out what is covered from
  // the gap between the window and the form rather than padding blindly.
  try
    Decor := TJDTView.Wrap(
      (TAndroidHelper.Activity.getWindow.getDecorView as ILocalObject).GetObjectID);
    if Decor = nil then
      Exit;
    Insets := Decor.getRootWindowInsets;
    if Insets = nil then
      Exit; // not attached yet, the timer tries again
    if not TPlatformServices.Current.SupportsPlatformService(
      IFMXScreenService, ScreenSvc) then
      Exit;
    Scale := ScreenSvc.GetScreenScale;
    if Scale <= 0 then
      Scale := 1;

    DecorH := Decor.getHeight / Scale;  // whole window, in form units
    FormH := Height;
    if (DecorH <= 0) or (FormH <= 0) then
      Exit;
    TopIn := Insets.getSystemWindowInsetTop / Scale;
    BotIn := Insets.getSystemWindowInsetBottom / Scale;

    // Window space the form doesn't use is space the bars can take
    // without covering anything.
    Gap := DecorH - FormH;
    if Gap < 0 then
      Gap := 0;
    Covered := TopIn + BotIn - Gap;
    if Covered < 0 then
      Covered := 0;
    PadBot := BotIn;
    if PadBot > Covered then
      PadBot := Covered;
    PadTop := Covered - PadBot;

    if (Abs(Padding.Top - PadTop) > 0.5) or
      (Abs(Padding.Bottom - PadBot) > 0.5) then
    begin
      Padding.Top := Round(PadTop);
      Padding.Bottom := Round(PadBot);
      FitPanels;
    end;
  except
    // never let a JNI problem stop the app; worst case the bar overlaps
  end;
{$ENDIF}
end;

procedure TfrmMain.FitDesktopWindow;
begin
  // On Windows and Mac open a phone-shaped window that fits the screen,
  // centred. Phones always run full screen, so nothing to do there.
{$IF not (DEFINED(IOS) or DEFINED(ANDROID))}
  ClientWidth := 390;
  ClientHeight := Min(780, Trunc(Screen.WorkAreaHeight) - 60);
  Left := Trunc(Screen.WorkAreaLeft + (Screen.WorkAreaWidth - Width) / 2);
  Top := Trunc(Screen.WorkAreaTop + (Screen.WorkAreaHeight - Height) / 2);
{$ENDIF}
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  FRuns[0].Free;
  FRuns[1].Free;
  FResults.Free;
end;

procedure TfrmMain.LoadSettings;
var
  Ini: TMemIniFile;
  FileName: string;
begin
  FTreeMode := tmSportsman; // most users race on a Sportsman tree
  FStageMode := smAuto;
  FTransMode := trAuto;
  FThrottleMode := thAuto;
  FPedalInput := piScreen;
  FUserLane := 0;
  FCarPreset := 4; // V8 sedan
  FCar := Presets[FCarPreset];
  FRaceLength := rlQuarter;
  FRunMode := rmElapsed;
  FSurface := sfPrepped;
  FImperial := False;
  FTreeSpeed := 0;
  FStartDelay := 0;
  FHandicap := False;
  FYourDial := DefaultYourDial;
  FOtherDial := DefaultOtherDial;
  FileName := SettingsFile;
  if (FileName = '') or not System.IOUtils.TFile.Exists(FileName) then
    Exit;
  try
    Ini := TMemIniFile.Create(FileName);
    try
      FTreeMode := TTreeMode(EnsureRange(Ini.ReadInteger('Options', 'Tree', Ord(tmSportsman)),
        Ord(Low(TTreeMode)), Ord(High(TTreeMode))));
      FStageMode := TStageMode(EnsureRange(Ini.ReadInteger('Options', 'Staging', 0),
        Ord(Low(TStageMode)), Ord(High(TStageMode))));
      FTransMode := TTransMode(EnsureRange(Ini.ReadInteger('Options', 'Trans', 0),
        Ord(Low(TTransMode)), Ord(High(TTransMode))));
      FThrottleMode := TThrottleMode(EnsureRange(Ini.ReadInteger('Options', 'Throttle', 0),
        Ord(Low(TThrottleMode)), Ord(High(TThrottleMode))));
      FPedalInput := TPedalInput(EnsureRange(Ini.ReadInteger('Options', 'PedalInput', 0),
        Ord(Low(TPedalInput)), Ord(High(TPedalInput))));
      FUserLane := EnsureRange(Ini.ReadInteger('Options', 'Lane', 0), 0, 1);
      FRunMode := TRunMode(EnsureRange(Ini.ReadInteger('Options', 'RunMode',
        Ord(rmElapsed)), Ord(Low(TRunMode)), Ord(High(TRunMode))));
      FRaceLength := TRaceLength(EnsureRange(Ini.ReadInteger('Options', 'Length',
        Ord(rlQuarter)), Ord(Low(TRaceLength)), Ord(High(TRaceLength))));
      FSurface := TSurface(EnsureRange(Ini.ReadInteger('Options', 'Surface', 0),
        Ord(Low(TSurface)), Ord(High(TSurface))));
      FImperial := Ini.ReadBool('Options', 'Imperial', False);

      // the car: a preset, then whatever was changed on the Car screen
      FCarPreset := EnsureRange(Ini.ReadInteger('Car', 'Preset', FCarPreset),
        0, PresetCount - 1);
      FCar := Presets[FCarPreset];
      FCar.PowerKW := EnsureRange(IniFloat(Ini, 'Car', 'PowerKW', FCar.PowerKW), 20.0, 5000.0);
      FCar.WeightKg := EnsureRange(IniFloat(Ini, 'Car', 'WeightKg', FCar.WeightKg), 100.0, 4000.0);
      FCar.Drive := TDrive(EnsureRange(Ini.ReadInteger('Car', 'Drive', Ord(FCar.Drive)),
        Ord(Low(TDrive)), Ord(High(TDrive))));
      FCar.Tyres := TTyres(EnsureRange(Ini.ReadInteger('Car', 'Tyres', Ord(FCar.Tyres)),
        Ord(Low(TTyres)), Ord(High(TTyres))));
      FCar.Turbo := Ini.ReadBool('Car', 'Turbo', FCar.Turbo);
      FCar.Gears := EnsureRange(Ini.ReadInteger('Car', 'Gears', FCar.Gears), 1, MaxGears);
      FCar.FinalDrive := EnsureRange(IniFloat(Ini, 'Car', 'FinalDrive', FCar.FinalDrive), 1.5, 8.0);
      FCar.ShiftRpm := EnsureRange(IniFloat(Ini, 'Car', 'ShiftRpm', FCar.ShiftRpm),
        1500.0, FCar.RevLimit);
      FCar.LaunchRpm := EnsureRange(IniFloat(Ini, 'Car', 'LaunchRpm', FCar.LaunchRpm),
        1000.0, FCar.RevLimit - 100);
      FCar.StallRpm := EnsureRange(IniFloat(Ini, 'Car', 'StallRpm', FCar.StallRpm),
        1000.0, FCar.RevLimit - 500);
      FTreeSpeed := EnsureRange(Ini.ReadInteger('Options', 'TreeSpeed', 0),
        Low(TreeSpeedsMs), High(TreeSpeedsMs));
      FStartDelay := EnsureRange(Ini.ReadInteger('Options', 'StartDelay', 0),
        Low(StartDelayNames), High(StartDelayNames));
      FHandicap := Ini.ReadBool('Options', 'Handicap', False);
      FYourDial := EnsureRange(Ini.ReadInteger('Options', 'YourDial',
        DefaultYourDial), MinDialIn, MaxDialIn);
      FOtherDial := EnsureRange(Ini.ReadInteger('Options', 'OtherDial',
        DefaultOtherDial), MinDialIn, MaxDialIn);
      FHideHowTo := Ini.ReadBool('Options', 'HideHowTo', False);
    finally
      Ini.Free;
    end;
  except
    // no settings yet, keep the defaults
  end;
end;

procedure TfrmMain.SaveSettings;
var
  Ini: TMemIniFile;
  FileName: string;
begin
  FileName := SettingsFile;
  if FileName = '' then
    Exit;
  try
    Ini := TMemIniFile.Create(FileName);
    try
      Ini.WriteInteger('Options', 'Tree', Ord(FTreeMode));
      Ini.WriteInteger('Options', 'Staging', Ord(FStageMode));
      Ini.WriteInteger('Options', 'Trans', Ord(FTransMode));
      Ini.WriteInteger('Options', 'Throttle', Ord(FThrottleMode));
      Ini.WriteInteger('Options', 'PedalInput', Ord(FPedalInput));
      Ini.WriteInteger('Options', 'Lane', FUserLane);
      Ini.WriteInteger('Options', 'Length', Ord(FRaceLength));
      Ini.WriteInteger('Options', 'RunMode', Ord(FRunMode));
      Ini.WriteInteger('Options', 'Surface', Ord(FSurface));
      Ini.WriteBool('Options', 'Imperial', FImperial);
      Ini.WriteInteger('Car', 'Preset', FCarPreset);
      IniWriteFloat(Ini, 'Car', 'PowerKW', FCar.PowerKW);
      IniWriteFloat(Ini, 'Car', 'WeightKg', FCar.WeightKg);
      Ini.WriteInteger('Car', 'Drive', Ord(FCar.Drive));
      Ini.WriteInteger('Car', 'Tyres', Ord(FCar.Tyres));
      Ini.WriteBool('Car', 'Turbo', FCar.Turbo);
      Ini.WriteInteger('Car', 'Gears', FCar.Gears);
      IniWriteFloat(Ini, 'Car', 'FinalDrive', FCar.FinalDrive);
      IniWriteFloat(Ini, 'Car', 'ShiftRpm', FCar.ShiftRpm);
      IniWriteFloat(Ini, 'Car', 'LaunchRpm', FCar.LaunchRpm);
      IniWriteFloat(Ini, 'Car', 'StallRpm', FCar.StallRpm);
      Ini.WriteInteger('Options', 'TreeSpeed', FTreeSpeed);
      Ini.WriteInteger('Options', 'StartDelay', FStartDelay);
      Ini.WriteBool('Options', 'Handicap', FHandicap);
      Ini.WriteInteger('Options', 'YourDial', FYourDial);
      Ini.WriteInteger('Options', 'OtherDial', FOtherDial);
      Ini.WriteBool('Options', 'HideHowTo', FHideHowTo);
      Ini.UpdateFile;
    finally
      Ini.Free;
    end;
  except
    // settings are a convenience only
  end;
end;

procedure TfrmMain.LoadHistory;
var
  Lines: TStringList;
  FileName: string;
  I, First: Integer;
  R: TRunResult;
begin
  FResults.Clear;
  FileName := HistoryFile;
  if (FileName = '') or not System.IOUtils.TFile.Exists(FileName) then
    Exit;
  try
    Lines := TStringList.Create;
    try
      Lines.LoadFromFile(FileName, TEncoding.UTF8);
      First := 0;
      if (Lines.Count > 0) and Lines[0].StartsWith(HistoryHeader) then
        First := 1;
      // a very long history: keep the newest
      if Lines.Count - First > MaxHistory then
        First := Lines.Count - MaxHistory;
      for I := First to Lines.Count - 1 do
        if DecodeRun(Lines[I], R) then
          FResults.Add(R);
    finally
      Lines.Free;
    end;
  except
    // an unreadable file: start a new history
  end;
end;

procedure TfrmMain.SaveHistory;
var
  Lines: TStringList;
  FileName: string;
  R: TRunResult;
begin
  FileName := HistoryFile;
  if FileName = '' then
    Exit;
  try
    if FResults.Count = 0 then
    begin
      if System.IOUtils.TFile.Exists(FileName) then
        System.IOUtils.TFile.Delete(FileName);
      Exit;
    end;
    Lines := TStringList.Create;
    try
      Lines.Add(HistoryHeader + #9 + '1');
      for R in FResults do
        Lines.Add(EncodeRun(R));
      Lines.SaveToFile(FileName, TEncoding.UTF8);
    finally
      Lines.Free;
    end;
  except
    // the history is a convenience only
  end;
end;

procedure TfrmMain.RecordEarlyEnd(How: TEarlyEnd);
var
  R: TRunResult;
begin
  // A run that ended before the finish line still goes in the history:
  // stopped, rolled too far (a red light) or stalled.
  if FResultIdx >= 0 then
  begin
    // you had already left: the reaction time is in, no elapsed time
    if FRaceDone then
      Exit;
    R := FResults[FResultIdx];
    R.Finished := False;
    R.Stopped := How = eeStopped;
    R.Stalled := How = eeStalled;
    FResults[FResultIdx] := R;
  end
  else
  begin
    R := Default(TRunResult);
    R.When := Now;
    R.Mode := FTreeMode;
    R.RunMode := FRunMode;
    R.RaceLength := FRaceLength;
    R.Handicap := FHandicap;
    R.Stopped := How = eeStopped;
    R.TooFar := How = eeTooFar;
    R.Stalled := How = eeStalled;
    R.Foul := R.TooFar;
    FResults.Add(R);
    FResultIdx := FResults.Count - 1;
  end;
  SaveHistory;
  UpdateStats;
end;

function TfrmMain.NowMs: Double;
begin
  Result := FWatch.Elapsed.TotalMilliseconds;
end;

function TfrmMain.OppLane: Integer;
begin
  Result := 1 - FUserLane;
end;

function TfrmMain.AmberGapMs: Double;
begin
  // Pro: how long the ambers are on before the green.
  // Sportsman: the time between one bulb and the next.
  if TreeSpeedsMs[FTreeSpeed] > 0 then
    Result := TreeSpeedsMs[FTreeSpeed]
  else if FTreeMode = tmPro then
    Result := ProAmberMs
  else
    Result := SportAmberMs;
end;

function TfrmMain.TreeLengthMs: Double;
begin
  // first amber to green
  if FTreeMode = tmPro then
    Result := AmberGapMs
  else
    Result := 3 * AmberGapMs;
end;

function TfrmMain.HandicapDelayMs(Lane: Integer): Double;
var
  Mine, Theirs: Integer;
begin
  // The car with the bigger dial-in (the slower one) gets its tree first;
  // the faster car waits for the difference.
  Result := 0;
  if not FHandicap then
    Exit;
  if Lane = FUserLane then
  begin
    Mine := FYourDial;
    Theirs := FOtherDial;
  end
  else
  begin
    Mine := FOtherDial;
    Theirs := FYourDial;
  end;
  if Mine < Theirs then
    Result := (Theirs - Mine) * 10.0; // hundredths of a second to ms
end;

function TfrmMain.GreenDueMs(Lane: Integer): Double;
begin
  Result := FLaneStartMs[Lane] + TreeLengthMs;
end;

function TfrmMain.LastGreenMs: Double;
begin
  Result := Max(GreenDueMs(0), GreenDueMs(1));
end;

function TfrmMain.PreStageLit(Lane: Integer): Boolean;
begin
  Result := (FCars[Lane].Pos >= 0) and (FCars[Lane].Pos < PreStageOffIn);
end;

function TfrmMain.StageLit(Lane: Integer): Boolean;
begin
  Result := (FCars[Lane].Pos >= StageBeamIn) and (FCars[Lane].Pos < TooFarIn);
end;

function TfrmMain.AmberLit(Lane, Index: Integer; T: Double): Boolean;
var
  Start: Double;
begin
  Result := False;
  if not (FPhase in [tpCountdown, tpGreen]) then
    Exit;
  if FTreeMode = tmPro then
    Result := (T >= FLaneStartMs[Lane]) and (T < GreenDueMs(Lane))
  else
  begin
    // Sportsman: top to bottom, each one on for one amber time
    Start := FLaneStartMs[Lane] + Index * AmberGapMs;
    Result := (T >= Start) and (T < Start + AmberGapMs);
  end;
end;

function TfrmMain.GreenLit(Lane: Integer; T: Double): Boolean;
begin
  Result := (FPhase in [tpCountdown, tpGreen]) and (T >= GreenDueMs(Lane));
  if (Lane = FUserLane) and FRedLit then
    Result := False;
end;

{ ---- pedals ---- }

function TfrmMain.AllPedals: Boolean;
begin
  // clutch and throttle need two fingers at once on screen, or foot sensors
  Result := FMultiTouch or (FPedalInput = piSensors);
end;

function TfrmMain.EffTrans: TTransMode;
begin
  if AllPedals then
    Result := FTransMode
  else
    Result := trAuto;
end;

function TfrmMain.EffThrottle: TThrottleMode;
begin
  if AllPedals then
    Result := FThrottleMode
  else
    Result := thAuto;
end;

function TfrmMain.PedalUsed(P: TPedal): Boolean;
begin
  case P of
    pdClutch:   Result := EffTrans = trManual;
    pdThrottle: Result := EffThrottle = thManual;
  else
    Result := True;
  end;
end;

function TfrmMain.CarHeld(const S: TPedals): Boolean;
begin
  // the car is held while the brake is on or, with a manual gearbox,
  // while the clutch is in
  Result := (pdBrake in S) or ((EffTrans = trManual) and (pdClutch in S));
end;

function TfrmMain.CarReady(const S: TPedals): Boolean;
begin
  // ready to start the tree: on the brake with an automatic; clutch in with
  // a manual (the brake may already be off, ready for the throttle)
  if EffTrans = trManual then
    Result := pdClutch in S
  else
    Result := pdBrake in S;
end;

function TfrmMain.ThrottleOpen: Boolean;
begin
  Result := (EffThrottle = thAuto) or (pdThrottle in FPressed);
end;

procedure TfrmMain.CreatePads;
var
  P: TPedal;
begin
  for P := Low(TPedal) to High(TPedal) do
  begin
    FPads[P] := TRectangle.Create(Self);
    FPads[P].Parent := layPads;
    FPads[P].XRadius := 16;
    FPads[P].YRadius := 16;
    FPads[P].Fill.Kind := TBrushKind.Solid;
    FPads[P].Fill.Color := clrPadIdle;
    FPads[P].Stroke.Kind := TBrushKind.Solid;
    FPads[P].Stroke.Color := PedalColors[P];
    FPads[P].Stroke.Thickness := 2;
    FPads[P].Tag := Ord(P);
    FPads[P].OnMouseDown := PadMouseDown;
    FPads[P].OnMouseUp := PadMouseUp;
    FPads[P].OnMouseLeave := PadMouseLeave;

    if P = pdThrottle then
    begin
      // rev bar: grows up from the bottom of the pad with the rpm
      FRevFill := TRectangle.Create(Self);
      FRevFill.Parent := FPads[P];
      FRevFill.XRadius := 16;
      FRevFill.YRadius := 16;
      FRevFill.Fill.Kind := TBrushKind.Solid;
      FRevFill.Fill.Color := TAlphaColor($55FFFFFF);
      FRevFill.Stroke.Kind := TBrushKind.None;
      FRevFill.HitTest := False;
      FRevFill.Height := 0;
    end;

    FPadLabels[P] := TLabel.Create(Self);
    FPadLabels[P].Parent := FPads[P];
    FPadLabels[P].Align := TAlignLayout.Client;
    FPadLabels[P].Text := PedalNames[P];
    StyleLabel(FPadLabels[P], 18, clrText, True, TTextAlign.Center);
    FPadLabels[P].WordWrap := True;
  end;
  layPadsResize(layPads);
  UpdatePads;
end;

procedure TfrmMain.layPadsResize(Sender: TObject);
var
  P: TPedal;
  Count, I: Integer;
  W, Gap: Single;
begin
  if FPads[pdBrake] = nil then
    Exit;
  Count := 0;
  for P := Low(TPedal) to High(TPedal) do
    if PedalUsed(P) then
      Inc(Count);
  Gap := 8;
  W := (layPads.Width - Gap * (Count - 1)) / Count;
  I := 0;
  for P := Low(TPedal) to High(TPedal) do
  begin
    FPads[P].Visible := PedalUsed(P);
    if FPads[P].Visible then
    begin
      FPads[P].SetBounds(I * (W + Gap), 0, W, layPads.Height);
      Inc(I);
    end;
  end;
  UpdateRevs(0);
end;

procedure TfrmMain.UpdatePads;
var
  P: TPedal;
begin
  for P := Low(TPedal) to High(TPedal) do
    if FPads[P] <> nil then
    begin
      if P in FPressed then
        FPads[P].Fill.Color := DimColor(PedalColors[P], 0.75)
      else
        FPads[P].Fill.Color := clrPadIdle;
    end;
end;

function TfrmMain.PedalsAt(const Touches: TTouches): TPedals;
var
  I: Integer;
  P: TPedal;
begin
  Result := [];
  for I := 0 to High(Touches) do
    for P := Low(TPedal) to High(TPedal) do
      if FPads[P].Visible and FPads[P].AbsoluteRect.Contains(Touches[I].Location) then
        Include(Result, P);
end;

procedure TfrmMain.FormTouch(Sender: TObject; const Touches: TTouches;
  const Action: TTouchAction);
var
  T, Stamp: Double;
  Under: TPedals;
begin
  T := NowMs; // timestamp first
  if not FTouchSeen then
  begin
    // real multi-touch is arriving, stop using the emulated mouse events
    FTouchSeen := True;
    FMousePedals := [];
  end;
  Under := PedalsAt(Touches);

  case Action of
    TTouchAction.Down, TTouchAction.Move:
      begin
        // Touches holds every finger that is down, so this is the full set.
        // If a lift was waiting to be resolved, it happened at its own time.
        Stamp := T;
        if FPendingUp then
          Stamp := FPendingUpMs;
        FPendingUp := False;
        FTouchPedals := Under;
        PedalsChanged(Stamp);
      end;
    TTouchAction.Up, TTouchAction.Cancel:
      begin
        if Length(Touches) <= 1 then
        begin
          // the finger in Touches is the one that lifted
          FPendingUp := False;
          if Length(Touches) = 0 then
            FTouchPedals := []
          else
            FTouchPedals := FTouchPedals - Under;
          PedalsChanged(T);
        end
        else
        begin
          // Several fingers listed and one of them lifted. Which one shows up
          // in the next event, which lists only the fingers still down; the
          // release is then dated to now.
          if not FPendingUp then
          begin
            FPendingUpMs := T;
            FPendingUnder := [];
          end;
          FPendingUnder := FPendingUnder + Under;
          FPendingUp := True;
        end;
      end;
  end;
end;

procedure TfrmMain.PadMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
var
  T: Double;
begin
  T := NowMs;
  if FTouchSeen then
    Exit;
  Include(FMousePedals, TPedal(TComponent(Sender).Tag));
  PedalsChanged(T);
end;

procedure TfrmMain.PadMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
var
  T: Double;
begin
  T := NowMs;
  if FTouchSeen then
    Exit;
  Exclude(FMousePedals, TPedal(TComponent(Sender).Tag));
  PedalsChanged(T);
end;

procedure TfrmMain.PadMouseLeave(Sender: TObject);
begin
  PadMouseUp(Sender, TMouseButton.mbLeft, [], 0, 0);
end;

function TfrmMain.KeyPedal(Key: Word; KeyChar: WideChar;
  out P: TPedal): Boolean;
begin
  // Space or B = brake, T = throttle, C = clutch. Platforms differ in what
  // they fill in (Windows sends Key on key down and key up and KeyChar only
  // on key down; Android may send either), so check both.
  Result := True;
  if (KeyChar = ' ') or (Key = vkSpace) or (KeyChar = 'b') or (KeyChar = 'B')
    or (Key = vkB) then
    P := pdBrake
  else if (KeyChar = 't') or (KeyChar = 'T') or (Key = vkT) then
    P := pdThrottle
  else if (KeyChar = 'c') or (KeyChar = 'C') or (Key = vkC) then
    P := pdClutch
  else
    Result := False;
end;

procedure TfrmMain.FormKeyDown(Sender: TObject; var Key: Word;
  var KeyChar: WideChar; Shift: TShiftState);
var
  T: Double;
  P: TPedal;
  IsSpace: Boolean;
begin
  // typing in a number box: B / T / C / Space / Enter are not pedals or
  // START there, and anything but a number is dropped
  if (Focused <> nil) and (Focused.GetObject is TEdit)
    and TEdit(Focused.GetObject).ParentedVisible then
  begin
    NumEditKeyDown(Focused.GetObject, Key, KeyChar, Shift);
    Exit;
  end;
  T := NowMs;
  IsSpace := (KeyChar = ' ') or (Key = vkSpace);
  // pedal keys (foot sensors, or Space on Windows), Enter starts a run
  if KeyPedal(Key, KeyChar, P) then
  begin
    // a held key repeats: only the first key down counts
    if not (P in FKeyPedals) then
    begin
      Include(FKeyPedals, P);
      if not IsSpace and not FSensorSeen then
      begin
        FSensorSeen := True; // B, T or C: a foot sensor board is plugged in
        UpdateSettingsTexts;
      end;
      PedalsChanged(T);
    end;
    KeyChar := #0;
    Key := 0;
  end
  else if Key = vkReturn then
  begin
    StartRun;
    Key := 0;
  end;
end;

procedure TfrmMain.FormKeyUp(Sender: TObject; var Key: Word;
  var KeyChar: WideChar; Shift: TShiftState);
var
  T: Double;
  P: TPedal;
begin
  T := NowMs;
  // Android Back button closes the top panel instead of quitting the app
  if Key = vkHardwareBack then
  begin
    if FDialogPanel.Visible then
      DialogCancelClick(nil)
    else if FSlipPanel.Visible then
      SlipDoneClick(nil)
    else if FAllPanel.Visible then
      AllDoneClick(nil)
    else if FCarPanel.Visible then
      CarDoneClick(nil)
    else if FSettingsPanel.Visible then
      SettingsDoneClick(nil)
    else
      Exit; // nothing open: Android goes back as usual
    Key := 0;
    Exit;
  end;
  if KeyPedal(Key, KeyChar, P) then
  begin
    Exclude(FKeyPedals, P);
    PedalsChanged(T);
    KeyChar := #0;
    Key := 0;
  end;
end;

procedure TfrmMain.PedalsChanged(T: Double);
var
  Old, New: TPedals;
  P: TPedal;
begin
  Old := FPressed;
  if FPedalInput = piSensors then
    New := FKeyPedals // the screen only shows the feet, a stray touch does nothing
  else
    New := FTouchPedals + FMousePedals + FKeyPedals;
  for P := Low(TPedal) to High(TPedal) do
    if not PedalUsed(P) then
      Exclude(New, P);
  if New = Old then
    Exit;
  FPressed := New;
  UpdatePads;

  // Letting the car go once the tree is running is the launch: the brake
  // with an automatic, the clutch with a manual
  if FRunning and not FUserLaunched
    and (FPhase in [tpWaiting, tpCountdown, tpGreen]) then
  begin
    if EffTrans = trAuto then
    begin
      if CarHeld(Old) and not CarHeld(New) then
        Launch(T);
    end
    else if (pdClutch in Old) and not (pdClutch in New) then
    begin
      if pdBrake in New then
        Stall('dropped the clutch on the brake')
      else if not ThrottleOpen then
        Stall('dropped the clutch with no throttle')
      else
        Launch(T);
    end;
  end;

  if FRunning then
    UpdateHint;
end;

{ ---- settings screen ---- }

procedure TfrmMain.CreateSettingsPanel;
var
  Scroll: TVertScrollBox;
  S: TSetting;
  T: TSettingTab;
  I: Integer;
begin
  FSettingsPanel := TRectangle.Create(Self);
  FSettingsPanel.Parent := Self;
  FSettingsPanel.Align := TAlignLayout.Contents;
  FSettingsPanel.Fill.Kind := TBrushKind.Solid;
  FSettingsPanel.Fill.Color := TAlphaColor($F0121212);
  FSettingsPanel.Stroke.Kind := TBrushKind.None;
  FSettingsPanel.HitTest := True; // swallow taps behind the panel
  FSettingsPanel.Visible := False;

  // The settings are split over three tabs (Tree, Race, Pedals) so each fits
  // on a phone; the box still scrolls in case a small screen needs it.
  Scroll := TVertScrollBox.Create(Self);
  Scroll.Parent := FSettingsPanel;
  Scroll.Align := TAlignLayout.Client;

  FSettingsBox := TLayout.Create(Self);
  FSettingsBox.Parent := Scroll;
  FSettingsBox.Align := TAlignLayout.Top;
  FSettingsBox.Margins.Left := 16;
  FSettingsBox.Margins.Right := 16;
  FSettingsBox.Margins.Top := 8;
  FSettingsBox.Height := 600;
  FSettingsBox.OnResize := SettingsBoxResize;

  // Everything in the box is placed by LayoutSettings, top to bottom: the
  // tab bar, the rows of the tab on show, a gap, then Done. (Aligned rows
  // kept the place they last had, so after switching tabs Done could end up
  // in the middle of the list.)
  FTabRow := TLayout.Create(Self);
  FTabRow.Parent := FSettingsBox;
  FTabRow.Height := SetRowH - 4;
  FTabRow.OnResize := TabRowResize;
  for T := Low(TSettingTab) to High(TSettingTab) do
  begin
    FTabButtons[T] := MakeButton(FTabRow, SettingTabNames[T], clrBtnOption,
      SettingTabClick);
    FTabButtons[T].Tag := Ord(T);
  end;

  for S := Low(TSetting) to High(TSetting) do
  begin
    FSettingButtons[S] := MakeButton(FSettingsBox, '', clrBtnOption, SettingButtonClick);
    FSettingButtons[S].Height := SetRowH - 8;
    FSettingButtons[S].Tag := Ord(S);
  end;

  // handicap dial-ins: "You [12.50]  Other [11.80]" (Race tab)
  FDialRow := TLayout.Create(Self);
  FDialRow.Parent := FSettingsBox;
  FDialRow.Height := SetRowH - 8;
  for I := 0 to 1 do
  begin
    FDialLabels[I] := TLabel.Create(Self);
    FDialLabels[I].Parent := FDialRow;
    FDialLabels[I].SetBounds(I * 150, 0, 64, SetRowH - 8);
    if I = 0 then
      FDialLabels[I].Text := 'You'
    else
      FDialLabels[I].Text := 'Other';
    StyleLabel(FDialLabels[I], 15, clrText, True, TTextAlign.Trailing);
    FDialLabels[I].TextSettings.VertAlign := TTextAlign.Center;

    // black text in a white box (see MakeNumEdit), digits and . only
    FDialEdits[I] := MakeNumEdit(FDialRow, True);
    TControl(FDialEdits[I].Parent).SetBounds(I * 150 + 70, 4, 76, SetRowH - 16);
    FDialEdits[I].MaxLength := 6;
  end;
  FDialEdits[0].Text := FormatDial(FYourDial);
  FDialEdits[1].Text := FormatDial(FOtherDial);

  // the allowed range, under the dial-in boxes
  FDialRange := TLabel.Create(Self);
  FDialRange.Parent := FSettingsBox;
  FDialRange.Height := 20;
  FDialRange.Text := Format('Dial-in range %s to %s s',
    [FormatDial(MinDialIn), FormatDial(MaxDialIn)]);
  StyleLabel(FDialRange, 13, clrSubtle, False, TTextAlign.Center);

  FSettingsDone := MakeButton(FSettingsBox, 'Done', clrBtnSettings, SettingsDoneClick);
  FSettingsDone.Height := SetRowH - 8;

  UpdateSettingsTexts;
  ShowSettingTab(tbTree);
end;

procedure TfrmMain.SettingsBoxResize(Sender: TObject);
begin
  LayoutSettings;
end;

procedure TfrmMain.LayoutSettings;
var
  S: TSetting;
  W, Y: Single;
begin
  if (FSettingsDone = nil) or FSettingsLaying then
    Exit;
  FSettingsLaying := True; // setting the box height below fires OnResize
  try
    W := FSettingsBox.Width;
    FTabRow.SetBounds(0, 0, W, SetRowH - 4);
    Y := SetRowH + 8;
    for S := Low(TSetting) to High(TSetting) do
      if FSettingButtons[S].Visible then
      begin
        FSettingButtons[S].SetBounds(0, Y, W, SetRowH - 8);
        Y := Y + SetRowH;
      end;
    if FDialRow.Visible then
    begin
      FDialRow.SetBounds(0, Y, W, SetRowH - 8);
      Y := Y + SetRowH - 6;
      FDialRange.SetBounds(0, Y, W, 20);
      Y := Y + 26;
    end;
    // a clear gap, then Done at the bottom of the list
    Y := Y + DoneGap;
    FSettingsDone.SetBounds(0, Y, W, SetRowH - 8);
    FSettingsBox.Height := Y + SetRowH + 8;
  finally
    FSettingsLaying := False;
  end;
end;

procedure TfrmMain.TabRowResize(Sender: TObject);
const
  Gap = 8;
var
  T: TSettingTab;
  W: Single;
begin
  if FTabButtons[High(TSettingTab)] = nil then
    Exit;
  W := (FTabRow.Width - Gap * Ord(High(TSettingTab))) / (Ord(High(TSettingTab)) + 1);
  for T := Low(TSettingTab) to High(TSettingTab) do
    FTabButtons[T].SetBounds(Ord(T) * (W + Gap), 0, W, FTabRow.Height);
end;

procedure TfrmMain.SettingTabClick(Sender: TObject);
begin
  Focused := nil; // a dial-in box may still be being edited
  ReadDialEdits;
  ShowSettingTab(TSettingTab(TComponent(Sender).Tag));
end;

procedure TfrmMain.ShowSettingTab(Tab: TSettingTab);
var
  S: TSetting;
  T: TSettingTab;
begin
  FSettingTab := Tab;
  for T := Low(TSettingTab) to High(TSettingTab) do
    if T = Tab then
      FTabButtons[T].Color := clrBtnSettings
    else
      FTabButtons[T].Color := clrBtnOption;
  for S := Low(TSetting) to High(TSetting) do
    FSettingButtons[S].Visible := SettingTabOf[S] = Tab;
  FDialRow.Visible := Tab = tbRace;
  FDialRange.Visible := FDialRow.Visible;
  LayoutSettings;
end;

function TfrmMain.TreeSpeedText: string;
begin
  if TreeSpeedsMs[FTreeSpeed] = 0 then
  begin
    if FTreeMode = tmPro then
      Result := 'NHRA 0.400 s'
    else
      Result := 'NHRA 0.500 s';
  end
  else
    Result := FormatSecs(TreeSpeedsMs[FTreeSpeed]) + ' s';
end;

procedure TfrmMain.ReadDialEdits;
begin
  if FDialEdits[0] = nil then
    Exit;
  FYourDial := ParseDial(FDialEdits[0].Text, FYourDial);
  FOtherDial := ParseDial(FDialEdits[1].Text, FOtherDial);
  FDialEdits[0].Text := FormatDial(FYourDial);
  FDialEdits[1].Text := FormatDial(FOtherDial);
end;

procedure TfrmMain.UpdateSettingsTexts;
const
  NeedsTouch = ' (needs multi-touch)';
var
  I: Integer;
begin
  FSettingButtons[stTree].Text := 'Tree: ' + TreeNames[FTreeMode];
  FSettingButtons[stSpeed].Text := 'Tree speed: ' + TreeSpeedText;
  FSettingButtons[stDelay].Text := 'Start delay: ' + StartDelayNames[FStartDelay];
  if FHandicap then
    FSettingButtons[stHandicap].Text := 'Handicap (dial-in): On'
  else
    FSettingButtons[stHandicap].Text := 'Handicap (dial-in): Off';
  if FDialEdits[0] <> nil then
    for I := 0 to 1 do
    begin
      FDialEdits[I].Enabled := FHandicap;
      TControl(FDialEdits[I].Parent).Enabled := FHandicap; // its white box
      if FHandicap then
        FDialLabels[I].Opacity := 1
      else
        FDialLabels[I].Opacity := 0.4;
    end;
  FSettingButtons[stLane].Text := 'Lane: ' + LaneNames[FUserLane];
  FSettingButtons[stStaging].Text := 'Staging: ' + StageNames[FStageMode];
  FSettingButtons[stPedalInput].Text := 'Pedal input: ' + PedalInputNames[FPedalInput];
  if FPedalInput = piSensors then
  begin
    if FSensorSeen then
      FSettingButtons[stPedalInput].Text := FSettingButtons[stPedalInput].Text + ' (connected)'
    else
      FSettingButtons[stPedalInput].Text := FSettingButtons[stPedalInput].Text + ' (press one)';
  end;
  FSettingButtons[stTrans].Text := 'Transmission: ' + TransNames[EffTrans];
  FSettingButtons[stThrottle].Text := 'Throttle: ' + ThrottleNames[EffThrottle];
  if not AllPedals then
  begin
    FSettingButtons[stTrans].Text := FSettingButtons[stTrans].Text + NeedsTouch;
    FSettingButtons[stThrottle].Text := FSettingButtons[stThrottle].Text + NeedsTouch;
  end;
  FSettingButtons[stTrans].Enabled := AllPedals;
  FSettingButtons[stThrottle].Enabled := AllPedals;

  FSettingButtons[stRunMode].Text := 'Mode: ' + RunModeNames[FRunMode];
  // the car and the track only matter when the cars race to the line
  FSettingButtons[stCar].Enabled := FRunMode = rmElapsed;
  FSettingButtons[stLength].Enabled := FRunMode = rmElapsed;
  FSettingButtons[stSurface].Enabled := FRunMode = rmElapsed;
  FSettingButtons[stUnits].Enabled := FRunMode = rmElapsed;
  FSettingButtons[stCar].Text := 'Car: ' + CarTitle + '  >';
  FSettingButtons[stLength].Text := 'Race: ' + RaceLengthNames[FRaceLength];
  FSettingButtons[stSurface].Text := 'Track: ' + SurfaceNames[FSurface];
  if FImperial then
    FSettingButtons[stUnits].Text := 'Units: hp, lb, mph'
  else
    FSettingButtons[stUnits].Text := 'Units: kW, kg, km/h';

end;

procedure TfrmMain.SettingButtonClick(Sender: TObject);
begin
  case TSetting(TComponent(Sender).Tag) of
    stTree:
      if FTreeMode = tmPro then FTreeMode := tmSportsman else FTreeMode := tmPro;
    stSpeed:
      if FTreeSpeed >= High(TreeSpeedsMs) then
        FTreeSpeed := Low(TreeSpeedsMs)
      else
        Inc(FTreeSpeed);
    stDelay:
      if FStartDelay >= High(StartDelayNames) then
        FStartDelay := Low(StartDelayNames)
      else
        Inc(FStartDelay);
    stHandicap:
      FHandicap := not FHandicap;
    stLane:
      FUserLane := 1 - FUserLane;
    stStaging:
      if FStageMode = smAuto then FStageMode := smManual else FStageMode := smAuto;
    stPedalInput:
      if FPedalInput = piScreen then FPedalInput := piSensors else FPedalInput := piScreen;
    stTrans:
      if FTransMode = trAuto then FTransMode := trManual else FTransMode := trAuto;
    stThrottle:
      if FThrottleMode = thAuto then FThrottleMode := thManual else FThrottleMode := thAuto;
    stCar:
      begin
        ReadDialEdits;
        SaveSettings;
        UpdateCarTexts;
        FCarPanel.Visible := True;
        FCarPanel.BringToFront;
        CarHostResize(nil);
        Exit;
      end;
    stRunMode:
      if FRunMode = rmElapsed then FRunMode := rmReaction else FRunMode := rmElapsed;
    stLength:
      FRaceLength := TRaceLength((Ord(FRaceLength) + 1) mod (Ord(High(TRaceLength)) + 1));
    stSurface:
      FSurface := TSurface((Ord(FSurface) + 1) mod (Ord(High(TSurface)) + 1));
    stUnits:
      FImperial := not FImperial;
  end;
  ReadDialEdits;
  SaveSettings;
  UpdateSettingsTexts;
end;

{ ---- car screen ---- }

const
  KwToHp = 1.341022;
  KgToLb = 2.204623;
  MsToKmh = 3.6;
  MsToMph = 2.236936;
  InchesPerM = 39.3701;

function TfrmMain.CarTitle: string;
begin
  Result := FCar.Name;
  if not SpecsEqual(FCar, Presets[FCarPreset]) then
    Result := Result + ' (modified)';
end;

function TfrmMain.PowerText(KW: Double): string;
begin
  if FImperial then
    Result := Format('%d hp', [Round(KW * KwToHp)])
  else
    Result := Format('%d kW', [Round(KW)]);
end;

function TfrmMain.WeightText(Kg: Double): string;
begin
  if FImperial then
    Result := Format('%d lb', [Round(Kg * KgToLb)])
  else
    Result := Format('%d kg', [Round(Kg)]);
end;

function TfrmMain.SpeedText(Ms: Double): string;
begin
  if FImperial then
    Result := Format('%.1f mph', [Ms * MsToMph], TFormatSettings.Invariant)
  else
    Result := Format('%.1f km/h', [Ms * MsToKmh], TFormatSettings.Invariant);
end;

procedure TfrmMain.CreateCarPanel;
const
  RowH = SetRowH;
  Rows = 11;
var
  Box: TLayout;
  Title: TLabel;
  Row: TLayout;
  Back: TRectangle;
  B: TTapButton;
  E: TEdit;
  F: TCarField;
  C: TCarCycle;
  Y: Single;

  function NewRow(H: Single): TLayout;
  begin
    Result := TLayout.Create(Self);
    Result.Parent := Box;
    Result.Align := TAlignLayout.Top;
    Result.Position.Y := Y; // keeps the order
    Result.Height := H - 6;
    Result.Margins.Bottom := 6;
    Y := Y + H;
  end;

  procedure Stepper(AF: TCarField);
  begin
    Row := NewRow(RowH);
    B := MakeButton(Row, '-', clrBtnOption, nil);
    B.Align := TAlignLayout.Left;
    B.Width := 52;
    B.Tag := Ord(AF) * 2;
    B.OnMouseDown := CarStepDown;
    B.OnMouseUp := CarStepUp;
    B.OnMouseLeave := CarStepLeave;
    B := MakeButton(Row, '+', clrBtnOption, nil);
    B.Align := TAlignLayout.Right;
    B.Width := 52;
    B.Tag := Ord(AF) * 2 + 1;
    B.OnMouseDown := CarStepDown;
    B.OnMouseUp := CarStepUp;
    B.OnMouseLeave := CarStepLeave;
    Back := TRectangle.Create(Self);
    Back.Parent := Row;
    Back.Align := TAlignLayout.Client;
    Back.Margins.Left := 6;
    Back.Margins.Right := 6;
    Back.XRadius := 10;
    Back.YRadius := 10;
    Back.Fill.Color := clrPanel;
    Back.Stroke.Kind := TBrushKind.None;
    Back.HitTest := False;
    if AF <> cfPreset then
    begin
      // the number is in a box: tap it to type a value on the number pad,
      // or use - / +
      // (black text in a white box, only the final drive takes a '.')
      E := MakeNumEdit(Back, AF = cfFinal);
      TControl(E.Parent).Align := TAlignLayout.Right;
      TControl(E.Parent).Width := 76;
      TControl(E.Parent).Margins.Rect := RectF(0, 5, 5, 5);
      E.MaxLength := 6;
      E.Tag := Ord(AF);
      E.OnChange := CarEditChange;
      FCarEdits[AF] := E;
    end;
    FCarValues[AF] := TLabel.Create(Self);
    FCarValues[AF].Parent := Back;
    FCarValues[AF].Align := TAlignLayout.Client;
    if AF = cfPreset then
      StyleLabel(FCarValues[AF], 15, clrText, True, TTextAlign.Center)
    else
    begin
      FCarValues[AF].Margins.Left := 8;
      StyleLabel(FCarValues[AF], 14, clrText, True, TTextAlign.Leading);
    end;
    FCarValues[AF].WordWrap := True;
  end;

begin
  FCarPanel := TRectangle.Create(Self);
  FCarPanel.Parent := Self;
  FCarPanel.Align := TAlignLayout.Contents;
  FCarPanel.Fill.Kind := TBrushKind.Solid;
  FCarPanel.Fill.Color := clrBackground;
  FCarPanel.Stroke.Kind := TBrushKind.None;
  FCarPanel.HitTest := True; // swallow taps behind the panel
  FCarPanel.Visible := False;

  // The rows scroll, so a box being typed in can be moved up clear of the
  // on-screen keyboard. CarHostResize keeps the rows centred.
  FCarHost := TLayout.Create(Self);
  FCarHost.Parent := FCarPanel;
  FCarHost.Align := TAlignLayout.Client;
  FCarHost.OnResize := CarHostResize;
  FCarScroll := TVertScrollBox.Create(Self);
  FCarScroll.Parent := FCarHost;
  FCarScroll.Align := TAlignLayout.Client;

  Box := TLayout.Create(Self);
  Box.Parent := FCarScroll;
  Box.Align := TAlignLayout.Top;
  Box.Height := RowH * Rows + DoneGap + 16;
  FCarBox := Box;
  Y := 0;

  Title := TLabel.Create(Self);
  Title.Parent := Box;
  Title.Align := TAlignLayout.Top;
  Title.Height := RowH;
  Title.Position.Y := Y;
  Title.Text := 'Car';
  StyleLabel(Title, 24, clrText, True, TTextAlign.Center);
  Y := Y + RowH;

  Stepper(cfPreset);
  Stepper(cfPower);
  Stepper(cfWeight);

  // drive, engine and tyres: tap to change
  Row := NewRow(RowH);
  Row.OnResize := CarCycleRowResize;
  for C := Low(TCarCycle) to High(TCarCycle) do
  begin
    FCarCycles[C] := MakeButton(Row, '', clrBtnOption, CarCycleClick);
    FCarCycles[C].Tag := Ord(C);
  end;
  CarCycleRowResize(Row);

  for F := cfGears to High(TCarField) do
    Stepper(F);

  Row := NewRow(RowH);
  FCarEstimate := TLabel.Create(Self);
  FCarEstimate.Parent := Row;
  FCarEstimate.Align := TAlignLayout.Client;
  StyleLabel(FCarEstimate, 13, clrSubtle, False, TTextAlign.Center);
  FCarEstimate.WordWrap := True;

  // a gap, then Done at the bottom
  Y := Y + DoneGap;
  Row := NewRow(RowH);
  B := MakeButton(Row, 'Done', clrBtnSettings, CarDoneClick);
  B.Align := TAlignLayout.Client;
end;

procedure TfrmMain.CarHostResize(Sender: TObject);
var
  Side, Top: Single;
begin
  if FCarBox = nil then
    Exit;
  // at most 320 wide, centred; up and down centred while there is room
  Side := Max(8.0, (FCarHost.Width - 320) / 2);
  Top := Max(8.0, (FCarHost.Height - FCarBox.Height) / 2);
  if (Abs(FCarBox.Margins.Left - Side) > 0.5) or
    (Abs(FCarBox.Margins.Top - Top) > 0.5) then
    FCarBox.Margins.Rect := RectF(Side, Top, Side, 8);
end;

procedure TfrmMain.CarCycleRowResize(Sender: TObject);
const
  Gap = 6;
var
  Row: TLayout;
  W: Single;
  C: TCarCycle;
begin
  if FCarCycles[High(TCarCycle)] = nil then
    Exit;
  Row := TLayout(Sender);
  W := (Row.Width - 2 * Gap) / 3;
  for C := Low(TCarCycle) to High(TCarCycle) do
    FCarCycles[C].SetBounds(Ord(C) * (W + Gap), 0, W, Row.Height);
end;

procedure TfrmMain.UpdateCarTexts;
var
  ET, Trap: Double;
  Gearbox: string;
  F: TCarField;
begin
  FCarUpdating := True; // filling in the boxes is not the user typing
  try
    FCarValues[cfPreset].Text := CarTitle;
    if FImperial then
    begin
      FCarValues[cfPower].Text := 'Power (hp)';
      FCarValues[cfWeight].Text := 'Weight (lb)';
    end
    else
    begin
      FCarValues[cfPower].Text := 'Power (kW)';
      FCarValues[cfWeight].Text := 'Weight (kg)';
    end;
    FCarValues[cfGears].Text := 'Gears';
    FCarValues[cfFinal].Text := 'Final drive';
    FCarValues[cfShift].Text := 'Shift at (rpm)';
    if EffTrans = trManual then
      FCarValues[cfLaunch].Text := 'Launch at (rpm)'
    else
      FCarValues[cfLaunch].Text := 'Stall speed (rpm)';
    for F := Low(TCarField) to High(TCarField) do
      if FCarEdits[F] <> nil then
        FCarEdits[F].Text := CarFieldText(F);
  finally
    FCarUpdating := False;
  end;

  FCarCycles[ccDrive].Text := DriveNames[FCar.Drive];
  if FCar.Turbo then
    FCarCycles[ccEngine].Text := 'Turbo'
  else
    FCarCycles[ccEngine].Text := 'No turbo';
  FCarCycles[ccTyres].Text := TyreNames[FCar.Tyres];

  // a good full-throttle run, so you can see what a change does
  EstimateRun(FCar, EffTrans = trManual, FSurface, FRaceLength, ET, Trap);
  Gearbox := LowerCase(TransNames[EffTrans]);
  if ET > 0 then
    FCarEstimate.Text := Format('Best run: %s in %s s at %s',
      [RaceLengthNames[FRaceLength], FormatET(ET), SpeedText(Trap)]) +
      sLineBreak + Format('(%s, %s gearbox)', [LowerCase(SurfaceNames[FSurface]), Gearbox])
  else
    FCarEstimate.Text := 'Too slow to reach the finish line';
end;

function TfrmMain.CarFieldText(F: TCarField): string;
begin
  // the number shown in a field's box, in the units shown
  case F of
    cfPower:
      if FImperial then
        Result := IntToStr(Round(FCar.PowerKW * KwToHp))
      else
        Result := IntToStr(Round(FCar.PowerKW));
    cfWeight:
      if FImperial then
        Result := IntToStr(Round(FCar.WeightKg * KgToLb))
      else
        Result := IntToStr(Round(FCar.WeightKg));
    cfGears:
      Result := IntToStr(FCar.Gears);
    cfFinal:
      Result := Format('%.2f', [FCar.FinalDrive], TFormatSettings.Invariant);
    cfShift:
      Result := IntToStr(Round(FCar.ShiftRpm));
    cfLaunch:
      if EffTrans = trManual then
        Result := IntToStr(Round(FCar.LaunchRpm))
      else
        Result := IntToStr(Round(FCar.StallRpm));
  else
    Result := '';
  end;
end;

function TfrmMain.ApplyCarText(F: TCarField; const S: string): Boolean;
var
  V: Double;
begin
  // accepts 3.9, 3.90 or 3,90; out of range values are pulled into range
  Result := TryStrToFloat(StringReplace(Trim(S), ',', '.', [rfReplaceAll]), V,
    TFormatSettings.Invariant);
  if not Result then
    Exit;
  case F of
    cfPower:
      begin
        if FImperial then
          V := V / KwToHp;
        FCar.PowerKW := EnsureRange(V, 20.0, 5000.0);
      end;
    cfWeight:
      begin
        if FImperial then
          V := V / KgToLb;
        FCar.WeightKg := EnsureRange(V, 100.0, 4000.0);
      end;
    cfGears:
      FCar.Gears := Round(EnsureRange(V, 1.0, MaxGears * 1.0));
    cfFinal:
      FCar.FinalDrive := EnsureRange(V, 1.5, 8.0);
    cfShift:
      FCar.ShiftRpm := EnsureRange(V, 1500.0, FCar.RevLimit);
    cfLaunch:
      if EffTrans = trManual then
        FCar.LaunchRpm := EnsureRange(V, 1000.0, FCar.RevLimit - 100)
      else
        FCar.StallRpm := EnsureRange(V, 1000.0, FCar.RevLimit - 500);
  else
    Result := False;
  end;
end;

procedure TfrmMain.ReadCarEdits;
var
  F: TCarField;
begin
  // take whatever was typed in any of the boxes
  for F := Low(TCarField) to High(TCarField) do
    if (FCarEdits[F] <> nil) and (FCarEdits[F].Text <> CarFieldText(F)) then
      ApplyCarText(F, FCarEdits[F].Text);
  SaveSettings;
  UpdateCarTexts; // shows the values as taken (and puts back a bad one)
end;

procedure TfrmMain.CarEditChange(Sender: TObject);
begin
  // Enter / Done on the keypad, or the box losing focus
  if FCarUpdating or FFiltering then
    Exit;
  ReadCarEdits;
end;

procedure TfrmMain.EditEnter(Sender: TObject);
begin
  // a box got focus: once the keyboard is up, make sure the box is in view
  FKbTimer.Enabled := False;
  FKbTimer.Enabled := True;
end;

function TfrmMain.MakeNumEdit(AParent: TFmxObject; Decimal: Boolean): TEdit;
var
  Box: TRectangle;
begin
  { A number box: black text on a white background on every platform (the
    platform styles drew dark text on the dark panels). The white is a
    rectangle behind the edit, so the caller places Result.Parent, not the
    edit. Typing anything other than digits (and one '.' when Decimal) is
    dropped as it is typed. }
  Box := TRectangle.Create(Self);
  Box.Parent := AParent;
  Box.Fill.Kind := TBrushKind.Solid;
  Box.Fill.Color := TAlphaColors.White;
  Box.Stroke.Kind := TBrushKind.Solid;
  Box.Stroke.Color := TAlphaColor($FF9E9E9E);
  Box.XRadius := 6;
  Box.YRadius := 6;

  Result := TEdit.Create(Self);
  Result.Parent := Box;
  Result.Align := TAlignLayout.Client;
  Result.Margins.Rect := RectF(2, 1, 2, 1);
  // no style background (falls back to the normal style if the platform
  // has no 'transparentedit'), so the white box shows through
  Result.StyleLookup := 'transparentedit';
  Result.StyledSettings := Result.StyledSettings - [TStyledSetting.FontColor,
    TStyledSetting.Size];
  Result.TextSettings.FontColor := TAlphaColors.Black;
  Result.TextSettings.Font.Size := 15;
  Result.TextSettings.HorzAlign := TTextAlign.Center;
  Result.Caret.Color := TAlphaColors.Black;
  if Decimal then
  begin
    Result.KeyboardType := TVirtualKeyboardType.DecimalNumberPad;
    Result.FilterChar := '0123456789.,';
  end
  else
  begin
    Result.KeyboardType := TVirtualKeyboardType.NumberPad;
    Result.FilterChar := '0123456789';
  end;
  Result.TagString := BoolToStr(Decimal, True);
  Result.ReturnKeyType := TReturnKeyType.Done;
  Result.OnChangeTracking := NumEditTracking;
  Result.OnKeyDown := NumEditKeyDown;
  Result.OnEnter := EditEnter;
end;

procedure TfrmMain.NumEditKeyDown(Sender: TObject; var Key: Word;
  var KeyChar: WideChar; Shift: TShiftState);
begin
  { A key typed into a number box: drop anything but a digit (or '.' / ','
    in a box that takes a decimal). Control keys (backspace, arrows, Tab)
    come with KeyChar #0 or below a space and pass, and so do Ctrl / Cmd
    shortcuts such as paste (the paste is cleaned up by NumEditTracking).
    FilterChar alone didn't stop letters on Windows. }
  if (KeyChar < ' ') or (ssCtrl in Shift) or (ssCommand in Shift)
    or not (Sender is TEdit) then
    Exit;
  if CharInSet(KeyChar, ['0'..'9']) then
    Exit;
  if SameText(TEdit(Sender).TagString, 'True') and CharInSet(KeyChar, ['.', ',']) then
    Exit;
  KeyChar := #0;
end;

procedure TfrmMain.NumEditTracking(Sender: TObject);
var
  E: TEdit;
begin
  { The text changed (typed, pasted, or from an on-screen keyboard that
    doesn't send key events). Clean it just after this event, once the edit
    has finished its own update; changing it inside the event could be
    undone by the edit. }
  if FFiltering or not (Sender is TEdit) then
    Exit;
  E := TEdit(Sender);
  CleanNumEdit(E);
  TThread.ForceQueue(nil,
    procedure
    begin
      CleanNumEdit(E);
    end);
end;

procedure TfrmMain.CleanNumEdit(E: TEdit);
var
  S, Clean: string;
  I, Caret: Integer;
  Decimal, HasPoint: Boolean;
  C: Char;
begin
  // digits only, plus one decimal point in a box that takes one (a comma
  // becomes a point)
  if FFiltering then
    Exit;
  Decimal := SameText(E.TagString, 'True');
  S := E.Text;
  Clean := '';
  HasPoint := False;
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if CharInSet(C, ['0'..'9']) then
      Clean := Clean + C
    else if Decimal and CharInSet(C, ['.', ',']) and not HasPoint then
    begin
      Clean := Clean + '.';
      HasPoint := True;
    end;
  end;
  if Clean = S then
    Exit;
  Caret := E.CaretPosition - (Length(S) - Length(Clean));
  FFiltering := True;
  try
    E.Text := Clean;
    E.CaretPosition := EnsureRange(Caret, 0, Length(Clean));
  finally
    FFiltering := False;
  end;
end;

procedure TfrmMain.FormVKShown(Sender: TObject; KeyboardVisible: Boolean;
  const Bounds: TRect);
var
  H: Single;
  Svc: IFMXScreenService;
begin
  H := Bounds.Height;
  // Some platforms report the keyboard in pixels rather than form units.
  // A keyboard is never most of the screen high, so that gives it away.
  if (H > ClientHeight * 0.75) and TPlatformServices.Current.SupportsPlatformService(
    IFMXScreenService, Svc) and (Svc.GetScreenScale > 1) then
    H := H / Svc.GetScreenScale;
  FKeyboardH := H;
  FitPanels;
  FKbTimer.Enabled := False;
  FKbTimer.Enabled := True;
end;

procedure TfrmMain.FormVKHidden(Sender: TObject; KeyboardVisible: Boolean;
  const Bounds: TRect);
begin
  FKeyboardH := 0;
  FitPanels;
end;

procedure TfrmMain.KbTimerTick(Sender: TObject);
begin
  FKbTimer.Enabled := False;
  ScrollFocusedIntoView;
end;

procedure TfrmMain.ScrollFocusedIntoView;
var
  C: TControl;
  P: TFmxObject;
  SB: TCustomScrollBox;
  R: TRectF;
  Over: Single;
begin
  if (FKeyboardH <= 0) or (Focused = nil) or not (Focused.GetObject is TControl) then
    Exit;
  C := TControl(Focused.GetObject);
  P := C.Parent;
  while (P <> nil) and not (P is TCustomScrollBox) do
    P := P.Parent;
  if P = nil then
    Exit;
  SB := TCustomScrollBox(P);
  // how far the box reaches down behind the keyboard (form coordinates)
  R := C.AbsoluteRect;
  Over := R.Bottom - (ClientHeight - FKeyboardH - 12);
  if Over > 0 then
    SB.ViewportPosition := PointF(SB.ViewportPosition.X, SB.ViewportPosition.Y + Over);
end;

procedure TfrmMain.ChangeCarField(F: TCarField; Dir: Integer);
var
  V, St: Double;
begin
  case F of
    cfPreset:
      begin
        FCarPreset := (FCarPreset + Dir + PresetCount) mod PresetCount;
        FCar := Presets[FCarPreset];
      end;
    cfPower:
      begin
        // steps in the units shown, bigger for big numbers
        if FImperial then V := FCar.PowerKW * KwToHp else V := FCar.PowerKW;
        if V < 250 then St := 5 else if V < 1300 then St := 10 else St := 50;
        V := Round(V / St) * St + Dir * St;
        if FImperial then V := V / KwToHp;
        FCar.PowerKW := EnsureRange(V, 20.0, 5000.0);
      end;
    cfWeight:
      begin
        if FImperial then
        begin
          V := FCar.WeightKg * KgToLb;
          if V < 1300 then St := 10 else St := 50;
          FCar.WeightKg := EnsureRange((Round(V / St) * St + Dir * St) / KgToLb, 100.0, 4000.0);
        end
        else
        begin
          V := FCar.WeightKg;
          if V < 600 then St := 5 else St := 25;
          FCar.WeightKg := EnsureRange(Round(V / St) * St + Dir * St, 100.0, 4000.0);
        end;
      end;
    cfGears:
      FCar.Gears := EnsureRange(FCar.Gears + Dir, 1, MaxGears);
    cfFinal:
      FCar.FinalDrive := EnsureRange((Round(FCar.FinalDrive * 20) + Dir) / 20, 1.5, 8.0);
    cfShift:
      FCar.ShiftRpm := EnsureRange(Round(FCar.ShiftRpm / 100) * 100.0 + Dir * 100.0,
        1500.0, FCar.RevLimit);
    cfLaunch:
      if EffTrans = trManual then
        FCar.LaunchRpm := EnsureRange(Round(FCar.LaunchRpm / 100) * 100.0 + Dir * 100.0,
          1000.0, FCar.RevLimit - 100)
      else
        FCar.StallRpm := EnsureRange(Round(FCar.StallRpm / 100) * 100.0 + Dir * 100.0,
          1000.0, FCar.RevLimit - 500);
  end;
  SaveSettings;
  UpdateCarTexts;
end;

procedure TfrmMain.CarStepDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
var
  Dir: Integer;
begin
  // change once now, then keep going while the button is held
  FRepeatTag := TComponent(Sender).Tag;
  if Odd(FRepeatTag) then Dir := 1 else Dir := -1;
  ChangeCarField(TCarField(FRepeatTag div 2), Dir);
  FRepeatTimer.Interval := 450;
  FRepeatTimer.Enabled := True;
end;

procedure TfrmMain.CarStepUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
begin
  FRepeatTimer.Enabled := False;
end;

procedure TfrmMain.CarStepLeave(Sender: TObject);
begin
  FRepeatTimer.Enabled := False;
end;

procedure TfrmMain.RepeatTimerTick(Sender: TObject);
var
  Dir: Integer;
begin
  FRepeatTimer.Interval := 70;
  if Odd(FRepeatTag) then Dir := 1 else Dir := -1;
  ChangeCarField(TCarField(FRepeatTag div 2), Dir);
end;

procedure TfrmMain.CarCycleClick(Sender: TObject);
begin
  case TCarCycle(TComponent(Sender).Tag) of
    ccDrive:
      FCar.Drive := TDrive((Ord(FCar.Drive) + 1) mod (Ord(High(TDrive)) + 1));
    ccEngine:
      FCar.Turbo := not FCar.Turbo;
    ccTyres:
      FCar.Tyres := TTyres((Ord(FCar.Tyres) + 1) mod (Ord(High(TTyres)) + 1));
  end;
  SaveSettings;
  UpdateCarTexts;
end;

procedure TfrmMain.CarDoneClick(Sender: TObject);
begin
  FRepeatTimer.Enabled := False;
  // a box may still be being typed in
  Focused := nil;
  ReadCarEdits;
  FCarPanel.Visible := False;
  UpdateSettingsTexts;
end;

{ ---- time slip ---- }

procedure TfrmMain.CreateSlipPanel;
var
  BtnRow: TLayout;
  OK: TTapButton;
begin
  FSlipPanel := TRectangle.Create(Self);
  FSlipPanel.Parent := Self;
  FSlipPanel.Align := TAlignLayout.Contents;
  FSlipPanel.Fill.Kind := TBrushKind.Solid;
  FSlipPanel.Fill.Color := TAlphaColor($C0000000);
  FSlipPanel.Stroke.Kind := TBrushKind.None;
  FSlipPanel.HitTest := True;
  FSlipPanel.Visible := False;

  FSlipBox := TRectangle.Create(Self);
  FSlipBox.Parent := FSlipPanel;
  FSlipBox.Align := TAlignLayout.Center;
  FSlipBox.Width := 320;
  FSlipBox.Height := 300;
  FSlipBox.XRadius := 12;
  FSlipBox.YRadius := 12;
  FSlipBox.Fill.Color := clrPanel;
  FSlipBox.Stroke.Color := clrSubtle;
  FSlipBox.Padding.Rect := RectF(12, 8, 12, 12);

  // the slip's lines (rebuilt for each slip), then Save and OK
  FSlipRows := TLayout.Create(Self);
  FSlipRows.Parent := FSlipBox;
  FSlipRows.Align := TAlignLayout.Top;
  FSlipRows.Position.Y := 0;
  FSlipRows.Height := 200;

  BtnRow := TLayout.Create(Self);
  BtnRow.Parent := FSlipBox;
  BtnRow.Align := TAlignLayout.Top;
  BtnRow.Position.Y := 1000; // below the lines
  BtnRow.Height := 44;
  BtnRow.Margins.Top := 8;
  BtnRow.OnResize := SlipBtnRowResize;
  FSlipSave := MakeButton(BtnRow, 'Save', clrBtnStart, SlipSaveClick);
  OK := MakeButton(BtnRow, 'OK', clrBtnSettings, SlipDoneClick);
  OK.Tag := 1;
end;

procedure TfrmMain.SlipBtnRowResize(Sender: TObject);
const
  Gap = 8;
var
  Row: TLayout;
  I: Integer;
  W: Single;
begin
  Row := TLayout(Sender);
  W := (Row.Width - Gap) / 2;
  // Save on the left, OK on the right
  for I := 0 to Row.ChildrenCount - 1 do
    if Row.Children[I] is TTapButton then
      TTapButton(Row.Children[I]).SetBounds(TTapButton(Row.Children[I]).Tag * (W + Gap),
        0, W, Row.Height);
end;

function TfrmMain.BuildSlip(const R: TRunResult; const Verdict: string;
  VerdictColor: TAlphaColor): string;
var
  S, Last: TSplit;
  Opp: Integer;
  Acc: string;

  procedure Add(const Kind, A, B, C: string);
  begin
    if Acc <> '' then
      Acc := Acc + '|';
    Acc := Acc + Kind + '^' + SlipCell(A) + '^' + SlipCell(B) + '^' + SlipCell(C);
  end;

  function SplitText(Lane: Integer; Sp: TSplit): string;
  begin
    if FRuns[Lane].SplitTime[Sp] > 0 then
      Result := FormatET(FRuns[Lane].SplitTime[Sp])
    else
      Result := '-';
  end;

  function SplitSpeed(Lane: Integer; Sp: TSplit): string;
  begin
    if FRuns[Lane].SplitTime[Sp] > 0 then
      Result := SpeedText(FRuns[Lane].SplitSpeed[Sp])
    else
      Result := '-';
  end;

begin
  // The slip is kept as text so it can be saved with the run and shown
  // again later. Each line: kind ^ caption ^ you ^ other lane, where kind is
  // D (date), H (bold heading), R (row), B (bold row) or V (verdict, with
  // its colour in place of "you").
  Acc := '';
  Opp := OppLane;
  Add('H', SurfaceNames[FSurface], 'YOU', 'OTHER');
  Add('D', FormatDateTime('ddd d mmm yyyy  hh:nn', R.When),
    RaceLengthNames[R.RaceLength], '');
  if R.Handicap then
    Add('R', 'Dial-in', FormatDial(FYourDial), FormatDial(FOtherDial));
  Add('R', 'Reaction', FormatSecs(R.ReactionMs), FormatSecs(R.OppReactionMs));
  Last := RaceSplit[R.RaceLength];
  for S := Low(TSplit) to Last do
  begin
    if S = Last then
      Add('B', SplitNames[S], SplitText(FUserLane, S), SplitText(Opp, S))
    else
      Add('R', SplitNames[S], SplitText(FUserLane, S), SplitText(Opp, S));
    if (S = spEighth) or (S = Last) then
      Add('R', '  speed', SplitSpeed(FUserLane, S), SplitSpeed(Opp, S));
  end;
  Add('V', Verdict, IntToHex(Int64(VerdictColor), 8), '');
  Result := Acc;
end;

procedure TfrmMain.ShowSlip(Index: Integer);
const
  RowH = 24;
var
  R: TRunResult;
  Lines, Cells: TArray<string>;
  I, Pass: Integer;
  Y, RowsW: Single;
  L: TLabel;
  Row: TLayout;

  function AddLabel(AParent: TFmxObject; const Text: string; AAlign: TAlignLayout;
    W: Single; Color: TAlphaColor; Bold: Boolean; HAlign: TTextAlign): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := AParent;
    Result.Align := AAlign;
    if W > 0 then
      Result.Width := W;
    Result.Text := Text;
    StyleLabel(Result, 14, Color, Bold, HAlign);
  end;

  procedure Place(C: TControl; H: Single);
  begin
    // Each line is put at its own Y, not top-aligned: with top alignment FMX
    // could stack the lines in another order (the YOU / OTHER line ended up
    // at the bottom of the slip).
    C.Align := TAlignLayout.None;
    C.SetBounds(0, Y, RowsW, H);
    C.Anchors := [TAnchorKind.akLeft, TAnchorKind.akTop, TAnchorKind.akRight];
    Y := Y + H;
  end;

  function NewRow: TLayout;
  begin
    Result := TLayout.Create(Self);
    Result.Parent := FSlipRows;
    Place(Result, RowH);
  end;

  procedure AddRow(const Caption, You, Other: string; Bold: Boolean);
  var
    Row: TLayout;
  begin
    Row := NewRow;
    AddLabel(Row, Caption, TAlignLayout.Left, 96, clrSubtle, Bold, TTextAlign.Leading);
    AddLabel(Row, Other, TAlignLayout.Right, 92, clrOpponent, Bold, TTextAlign.Trailing);
    AddLabel(Row, You, TAlignLayout.Client, 0, clrYou, Bold, TTextAlign.Trailing);
  end;

begin
  if (Index < 0) or (Index >= FResults.Count) then
    Exit;
  R := FResults[Index];
  if R.Slip = '' then
    Exit;
  FSlipIdx := Index;
  FSlipRows.DeleteChildren;
  Y := 0;
  RowsW := FSlipBox.Width - FSlipBox.Padding.Left - FSlipBox.Padding.Right;

  L := AddLabel(FSlipRows, 'TIME SLIP', TAlignLayout.None, 0, clrText, True,
    TTextAlign.Center);
  Place(L, 34);

  Lines := R.Slip.Split(['|']);
  // the YOU / OTHER heading first, right under TIME SLIP, then the rest in
  // order (slips saved by older versions have the date line first)
  for Pass := 0 to 1 do
  for I := 0 to High(Lines) do
  begin
    Cells := Lines[I].Split(['^']);
    if Length(Cells) < 2 then
      Continue;
    SetLength(Cells, 4); // missing cells are empty
    if (Cells[0] = 'H') <> (Pass = 0) then
      Continue;
    if Cells[0] = 'D' then
    begin
      // date and time on the left, race length on the right
      Row := NewRow;
      AddLabel(Row, Cells[2], TAlignLayout.Right, 80, clrSubtle, False, TTextAlign.Trailing);
      AddLabel(Row, Cells[1], TAlignLayout.Client, 0, clrSubtle, False, TTextAlign.Leading);
    end
    else if Cells[0] = 'H' then
      AddRow(Cells[1], Cells[2], Cells[3], True)
    else if Cells[0] = 'B' then
      AddRow(Cells[1], Cells[2], Cells[3], True)
    else if Cells[0] = 'R' then
      AddRow(Cells[1], Cells[2], Cells[3], False)
    else if Cells[0] = 'V' then
    begin
      L := AddLabel(FSlipRows, Cells[1], TAlignLayout.None, 0,
        TAlphaColor(StrToInt64Def('$' + Cells[2], Int64(clrText))), True,
        TTextAlign.Center);
      Place(L, 44);
      L.TextSettings.Font.Size := 18;
      L.WordWrap := True;
    end;
  end;
  FSlipRows.Height := Y;

  UpdateSlipSave;
  FSlipBox.Height := Y + 8 + 44 + FSlipBox.Padding.Top + FSlipBox.Padding.Bottom;
  FSlipPanel.Visible := True;
  FSlipPanel.BringToFront;
end;

procedure TfrmMain.UpdateSlipSave;
var
  Kept: Boolean;
begin
  Kept := (FSlipIdx >= 0) and (FSlipIdx < FResults.Count)
    and FResults[FSlipIdx].SlipKept;
  if Kept then
  begin
    FSlipSave.Text := 'Saved';
    FSlipSave.Color := clrBtnOption;
  end
  else
  begin
    FSlipSave.Text := 'Save';
    FSlipSave.Color := clrBtnStart;
  end;
end;

procedure TfrmMain.SlipSaveClick(Sender: TObject);
var
  R: TRunResult;
begin
  // keep this slip with the run in the history file
  if (FSlipIdx < 0) or (FSlipIdx >= FResults.Count) then
    Exit;
  R := FResults[FSlipIdx];
  if R.SlipKept or (R.Slip = '') then
    Exit;
  R.SlipKept := True;
  FResults[FSlipIdx] := R;
  SaveHistory;
  UpdateSlipSave;
  UpdateStats; // the history lists mark runs with a saved slip
end;

procedure TfrmMain.SlipDoneClick(Sender: TObject);
begin
  FSlipPanel.Visible := False;
end;

{ ---- history ---- }

procedure TfrmMain.CreateHistoryBox;
begin
  // The box on the right of the tree: the latest runs, newest at the top,
  // each with its reaction time and elapsed time; tap one for its time slip.
  // ALL at the bottom lists every run.
  rectHistory.Width := 104;
  lblHistory.Visible := False; // replaced by the rows below

  FAllButton := MakeButton(rectHistory, 'ALL', clrBtnSettings, AllButtonClick);
  FAllButton.Align := TAlignLayout.Bottom;
  FAllButton.Height := 34;
  FAllButton.Margins.Rect := RectF(6, 4, 6, 6);
  FAllButton.Text := 'ALL';

  FHistoryList := TLayout.Create(Self);
  FHistoryList.Parent := rectHistory;
  FHistoryList.Align := TAlignLayout.Client;
  FHistoryList.Margins.Rect := RectF(4, 2, 4, 2);
  FHistoryList.ClipChildren := True;
  FHistoryList.OnResize := HistoryListResize;
end;

procedure TfrmMain.HistoryListResize(Sender: TObject);
const
  HRowH = 40;
begin
  // rebuild only when a different number of runs fits
  if Max(1, Trunc(FHistoryList.Height / HRowH)) <> FHistoryFit then
    RefreshHistoryBox;
end;

procedure TfrmMain.RefreshHistoryBox;
const
  HRowH = 40;
var
  I, Shown: Integer;
  Y: Single;
begin
  if FHistoryList = nil then
    Exit;
  FHistoryFit := Max(1, Trunc(FHistoryList.Height / HRowH));
  FHistoryList.BeginUpdate;
  try
    FHistoryList.DeleteChildren;
    Y := 0;
    Shown := 0;
    I := FResults.Count - 1;
    while (I >= 0) and (Shown < FHistoryFit) do
    begin
      MakeRunRow(FHistoryList, I, Y, HRowH - 4, False);
      Y := Y + HRowH;
      Inc(Shown);
      Dec(I);
    end;
  finally
    FHistoryList.EndUpdate;
  end;
end;

function TfrmMain.RTText(const R: TRunResult): string;
begin
  if R.Launched then
    Result := FormatSecs(R.ReactionMs)
  else if R.TooFar then
    Result := 'RED'
  else if R.Stalled then
    Result := 'STALL'
  else
    Result := '-.---';
end;

function TfrmMain.ETText(Index: Integer): string;
var
  R: TRunResult;
begin
  R := FResults[Index];
  if R.Finished then
    Result := FormatET(R.ET)
  else if R.TooFar then
    Result := 'TOO FAR'
  else if R.Stalled then
    Result := '-'
  else if R.Stopped then
    Result := 'STOP'
  else if R.RunMode = rmReaction then
    Result := '-'           // a reaction time run has no elapsed time
  else if (Index = FResultIdx) and FRunning then
    Result := '-.--'        // still on its way down the track
  else
    Result := 'DNF';
end;

function TfrmMain.OutcomeText(Index: Integer): string;
var
  R: TRunResult;
begin
  R := FResults[Index];
  if R.TooFar then
    Result := 'RED LIGHT (too far)'
  else if R.Stalled then
    Result := 'STALLED'
  else if R.Foul then
    Result := 'RED LIGHT'
  else if R.Stopped then
    Result := 'STOPPED'
  else if R.RunMode = rmReaction then
    Result := ''
  else
    case R.Outcome of
      ocWin: Result := 'WIN';
      ocLoss:
        if R.BrokeOut then
          Result := 'BROKE OUT'
        else
          Result := 'LOSS';
      ocTie: Result := 'DEAD HEAT';
    else
      if (Index = FResultIdx) and FRunning then
        Result := ''
      else
        Result := 'DNF';
    end;
end;

procedure TfrmMain.MakeRunRow(AParent: TFmxObject; Index: Integer; Y, H: Single;
  Full: Boolean);
var
  R: TRunResult;
  Row, Badge: TRectangle;
  Inner: TLayout;
  L1, L2: TLabel;
  BL: TLabel;
  Dot: TCircle;
  RTColor: TAlphaColor;
  S: string;
begin
  R := FResults[Index];
  Row := TRectangle.Create(Self);
  Row.Parent := AParent;
  Row.Align := TAlignLayout.Top;
  Row.Position.Y := Y; // keeps the order, newest first
  Row.Height := H;
  Row.Margins.Bottom := 4;
  Row.XRadius := 8;
  Row.YRadius := 8;
  Row.Fill.Kind := TBrushKind.Solid;
  if Full then
    Row.Fill.Color := clrPanel
  else
    Row.Fill.Color := clrHousing;
  Row.Stroke.Kind := TBrushKind.None;
  Row.HitTest := True;
  Row.Tag := Index;
  Row.OnClick := RunRowClick;

  if R.Foul then
    RTColor := clrRed
  else if R.Launched then
    RTColor := clrGreen
  else
    RTColor := clrSubtle;

  // saved time slip: a SLIP badge (ALL list) or an amber dot (main screen)
  if R.SlipKept then
  begin
    if Full then
    begin
      Badge := TRectangle.Create(Self);
      Badge.Parent := Row;
      Badge.Align := TAlignLayout.Right;
      Badge.Width := 48;
      Badge.Margins.Rect := RectF(4, 14, 8, 14);
      Badge.XRadius := 6;
      Badge.YRadius := 6;
      Badge.Fill.Color := clrAmber;
      Badge.Stroke.Kind := TBrushKind.None;
      Badge.HitTest := False;
      BL := TLabel.Create(Self);
      BL.Parent := Badge;
      BL.Align := TAlignLayout.Client;
      BL.Text := 'SLIP';
      StyleLabel(BL, 12, clrBackground, True, TTextAlign.Center);
    end
    else
    begin
      Dot := TCircle.Create(Self);
      Dot.Parent := Row;
      Dot.Align := TAlignLayout.Right;
      Dot.Width := 8;
      Dot.Margins.Rect := RectF(0, (H - 8) / 2, 5, (H - 8) / 2);
      Dot.Fill.Color := clrAmber;
      Dot.Stroke.Kind := TBrushKind.None;
      Dot.HitTest := False;
    end;
  end;

  Inner := TLayout.Create(Self);
  Inner.Parent := Row;
  Inner.Align := TAlignLayout.Client;
  Inner.Margins.Rect := RectF(6, 2, 2, 2);
  Inner.HitTest := False;

  L1 := TLabel.Create(Self);
  L1.Parent := Inner;
  L1.Align := TAlignLayout.Top;
  L2 := TLabel.Create(Self);
  L2.Parent := Inner;
  L2.Align := TAlignLayout.Client;
  if Full then
  begin
    // #12  Wed 9 Dec 26  14:32   WIN
    // RT 0.123   ET 12.345   1/4 mile
    L1.Height := (H - 4) / 2;
    S := Format('#%d  %s', [Index + 1, FormatDateTime('ddd d mmm yy  hh:nn', R.When)]);
    if OutcomeText(Index) <> '' then
      S := S + '   ' + OutcomeText(Index);
    L1.Text := S;
    StyleLabel(L1, 13, clrSubtle, True, TTextAlign.Leading);
    S := 'RT ' + RTText(R) + '    ET ' + ETText(Index);
    if R.RunMode = rmElapsed then
      S := S + '    ' + RaceLengthNames[R.RaceLength]
    else
      S := S + '    reaction time run';
    L2.Text := S;
    StyleLabel(L2, 14, clrText, True, TTextAlign.Leading);
  end
  else
  begin
    // two short lines: RT 0.123 / ET 12.345
    L1.Height := (H - 4) / 2;
    L1.Text := 'RT ' + RTText(R);
    StyleLabel(L1, 12, RTColor, True, TTextAlign.Leading);
    L2.Text := 'ET ' + ETText(Index);
    StyleLabel(L2, 12, clrText, False, TTextAlign.Leading);
  end;
  L1.TextSettings.WordWrap := False;
  L2.TextSettings.WordWrap := False;
  L1.TextSettings.VertAlign := TTextAlign.Center;
  L2.TextSettings.VertAlign := TTextAlign.Center;
end;

procedure TfrmMain.RunRowClick(Sender: TObject);
begin
  OpenRun(TComponent(Sender).Tag);
end;

procedure TfrmMain.OpenRun(Index: Integer);
var
  R: TRunResult;
  Head, Why: string;
begin
  if FRunning or (Index < 0) or (Index >= FResults.Count) then
    Exit;
  R := FResults[Index];
  // a slip from this session (save it from there) or one saved earlier
  if R.Slip <> '' then
  begin
    ShowSlip(Index);
    Exit;
  end;
  Head := FormatDateTime('ddd d mmm yyyy  hh:nn', R.When) + sLineBreak +
    'RT ' + RTText(R) + '    ET ' + ETText(Index);
  if R.RunMode = rmReaction then
    Why := 'Reaction time run: no race, so no time slip.'
  else if not R.Finished then
    Why := 'The run did not finish, so there is no time slip.'
  else
    Why := 'Time Slip not stored.';
  ShowDialog(Format('Run #%d', [Index + 1]), Head + sLineBreak + sLineBreak + Why,
    'OK', '', clrBtnSettings, nil);
end;

procedure TfrmMain.CreateAllPanel;
var
  Done: TTapButton;
begin
  FAllPanel := TRectangle.Create(Self);
  FAllPanel.Parent := Self;
  FAllPanel.Align := TAlignLayout.Contents;
  FAllPanel.Fill.Kind := TBrushKind.Solid;
  FAllPanel.Fill.Color := clrBackground;
  FAllPanel.Stroke.Kind := TBrushKind.None;
  FAllPanel.HitTest := True; // swallow taps behind the panel
  FAllPanel.Visible := False;

  FAllTitle := TLabel.Create(Self);
  FAllTitle.Parent := FAllPanel;
  FAllTitle.Align := TAlignLayout.Top;
  FAllTitle.Height := 44;
  FAllTitle.Margins.Rect := RectF(16, 8, 16, 4);
  FAllTitle.Text := 'All runs';
  StyleLabel(FAllTitle, 22, clrText, True, TTextAlign.Center);

  // Done at the bottom, a gap above it
  Done := MakeButton(FAllPanel, 'Done', clrBtnSettings, AllDoneClick);
  Done.Align := TAlignLayout.Bottom;
  Done.Height := SetRowH - 8;
  Done.Margins.Rect := RectF(16, DoneGap, 16, 12);

  // every run, newest first, with a scroll bar that stays on the side
  FAllScroll := TVertScrollBox.Create(Self);
  FAllScroll.Parent := FAllPanel;
  FAllScroll.Align := TAlignLayout.Client;
  FAllScroll.Margins.Rect := RectF(12, 0, 4, 0);
  FAllScroll.ShowScrollBars := True;
  FAllScroll.AutoHide := False;

  FAllList := TLayout.Create(Self);
  FAllList.Parent := FAllScroll;
  FAllList.Align := TAlignLayout.Top;
  FAllList.Margins.Right := 10; // room for the scroll bar
  FAllList.Height := 40;
end;

procedure TfrmMain.RefreshAllList;
const
  ARowH = 56;
var
  I, N: Integer;
  Y: Single;
  L: TLabel;
begin
  if FAllList = nil then
    Exit;
  N := FResults.Count;
  if N = 0 then
    FAllTitle.Text := 'All runs'
  else
    FAllTitle.Text := Format('All runs (%d)', [N]);
  FAllList.BeginUpdate;
  try
    FAllList.DeleteChildren;
    Y := 0;
    for I := N - 1 downto 0 do
    begin
      MakeRunRow(FAllList, I, Y, ARowH - 4, True);
      Y := Y + ARowH;
    end;
    if N = 0 then
    begin
      L := TLabel.Create(Self);
      L.Parent := FAllList;
      L.Align := TAlignLayout.Top;
      L.Height := 40;
      L.Text := 'No runs yet';
      StyleLabel(L, 15, clrSubtle, False, TTextAlign.Center);
      Y := 40;
    end;
    FAllList.Height := Y;
  finally
    FAllList.EndUpdate;
  end;
end;

procedure TfrmMain.AllButtonClick(Sender: TObject);
begin
  if FRunning then
    Exit;
  RefreshAllList;
  FAllScroll.ViewportPosition := PointF(0, 0);
  FAllPanel.Visible := True;
  FAllPanel.BringToFront;
end;

procedure TfrmMain.AllDoneClick(Sender: TObject);
begin
  FAllPanel.Visible := False;
end;

{ ---- message / confirmation box ---- }

procedure TfrmMain.CreateDialogPanel;
var
  Row: TLayout;
begin
  FDialogPanel := TRectangle.Create(Self);
  FDialogPanel.Parent := Self;
  FDialogPanel.Align := TAlignLayout.Contents;
  FDialogPanel.Fill.Kind := TBrushKind.Solid;
  FDialogPanel.Fill.Color := TAlphaColor($C0000000);
  FDialogPanel.Stroke.Kind := TBrushKind.None;
  FDialogPanel.HitTest := True;
  FDialogPanel.Visible := False;

  FDialogBox := TRectangle.Create(Self);
  FDialogBox.Parent := FDialogPanel;
  FDialogBox.Align := TAlignLayout.Center;
  FDialogBox.Width := 300;
  FDialogBox.Height := 250;
  FDialogBox.XRadius := 12;
  FDialogBox.YRadius := 12;
  FDialogBox.Fill.Color := clrPanel;
  FDialogBox.Stroke.Color := clrSubtle;
  FDialogBox.Padding.Rect := RectF(16, 12, 16, 16);

  FDialogTitle := TLabel.Create(Self);
  FDialogTitle.Parent := FDialogBox;
  FDialogTitle.Align := TAlignLayout.Top;
  FDialogTitle.Height := 32;
  StyleLabel(FDialogTitle, 18, clrText, True, TTextAlign.Center);

  Row := TLayout.Create(Self);
  Row.Parent := FDialogBox;
  Row.Align := TAlignLayout.Bottom;
  Row.Height := 44;
  Row.Margins.Top := 12;
  Row.OnResize := DialogRowResize;
  FDialogCancel := MakeButton(Row, 'Cancel', clrBtnOption, DialogCancelClick);
  FDialogOk := MakeButton(Row, 'OK', clrBtnSettings, DialogOkClick);

  // "Don't show again", above the buttons (how-to card only)
  FDialogCheck := TCheckBox.Create(Self);
  FDialogCheck.Parent := FDialogBox;
  FDialogCheck.Align := TAlignLayout.Bottom;
  FDialogCheck.Height := 32;
  FDialogCheck.Margins.Top := 8;
  FDialogCheck.Text := 'Don''t show again';
  FDialogCheck.StyledSettings := FDialogCheck.StyledSettings -
    [TStyledSetting.FontColor, TStyledSetting.Size];
  FDialogCheck.TextSettings.FontColor := clrText;
  FDialogCheck.TextSettings.Font.Size := 15;
  FDialogCheck.Visible := False;
  FDialogCheck.OnChange := HowToCheckChange;

  FDialogText := TLabel.Create(Self);
  FDialogText.Parent := FDialogBox;
  FDialogText.Align := TAlignLayout.Client;
  StyleLabel(FDialogText, 15, clrText, False, TTextAlign.Center);
  FDialogText.WordWrap := True;
end;

procedure TfrmMain.DialogRowResize(Sender: TObject);
const
  Gap = 8;
var
  Row: TLayout;
  W: Single;
begin
  Row := TLayout(Sender);
  if FDialogCancel.Visible then
  begin
    // Cancel on the left, the action on the right
    W := (Row.Width - Gap) / 2;
    FDialogCancel.SetBounds(0, 0, W, Row.Height);
    FDialogOk.SetBounds(W + Gap, 0, W, Row.Height);
  end
  else
    FDialogOk.SetBounds(0, 0, Row.Width, Row.Height);
end;

procedure TfrmMain.ShowDialog(const Title, Text, OkText, CancelText: string;
  OkColor: TAlphaColor; const Action: TProc);
begin
  // OkText runs Action; no CancelText = just an OK button
  FDialogTitle.Text := Title;
  FDialogText.Text := Text;
  FDialogOk.Text := OkText;
  FDialogOk.Color := OkColor;
  FDialogCancel.Text := CancelText;
  FDialogCancel.Visible := CancelText <> '';
  FDialogAction := Action;
  // the normal size, without the how-to card's check box
  FDialogBox.Height := 250;
  FDialogCheck.Visible := False;
  StyleLabel(FDialogText, 15, clrText, False, TTextAlign.Center);
  FDialogText.TextSettings.VertAlign := TTextAlign.Center;
  DialogRowResize(FDialogOk.Parent);
  FDialogPanel.Visible := True;
  FDialogPanel.BringToFront;
end;

procedure TfrmMain.ShowHowTo;
const
  HowTo =
    '1. Press START. Both cars roll up and stage.' + sLineBreak + sLineBreak +
    '2. Hold the BRAKE pad (space bar on a computer) while the ambers count down.'
    + sLineBreak + sLineBreak +
    '3. Let go on GREEN to launch. Too soon is a red light.' + sLineBreak + sLineBreak +
    '4. Your reaction time (RT) and elapsed time (ET) show in the history. ' +
    'Tap a run to see its time slip.' + sLineBreak + sLineBreak +
    '5. The gear button opens Settings: tree, race, car and pedals.';
begin
  ShowDialog('How to race', HowTo, 'Got it', '', clrBtnSettings, nil);
  StyleLabel(FDialogText, 14, clrText, False, TTextAlign.Leading);
  FDialogText.TextSettings.VertAlign := TTextAlign.Leading;
  FDialogCheck.IsChecked := FHideHowTo;
  FDialogCheck.Visible := True;
  FDialogBox.Height := 440;
end;

procedure TfrmMain.HowToCheckChange(Sender: TObject);
begin
  // saved straight away, whichever way the card is closed
  if not FDialogCheck.Visible then
    Exit;
  FHideHowTo := FDialogCheck.IsChecked;
  SaveSettings;
end;

procedure TfrmMain.DialogOkClick(Sender: TObject);
var
  Action: TProc;
begin
  FDialogPanel.Visible := False;
  Action := FDialogAction;
  FDialogAction := nil;
  if Assigned(Action) then
    Action();
end;

procedure TfrmMain.DialogCancelClick(Sender: TObject);
begin
  FDialogPanel.Visible := False;
  FDialogAction := nil;
end;

function TfrmMain.OverlayOpen: Boolean;
begin
  Result := FSettingsPanel.Visible or FCarPanel.Visible or FSlipPanel.Visible
    or FAllPanel.Visible or FDialogPanel.Visible;
end;

procedure TfrmMain.btnSettingsClick(Sender: TObject);
begin
  if FRunning or OverlayOpen then
    Exit;
  UpdateSettingsTexts;
  FSettingsPanel.Visible := True;
  FSettingsPanel.BringToFront;
end;

procedure TfrmMain.SettingsDoneClick(Sender: TObject);
begin
  // the dial-in boxes may still be being edited
  Focused := nil;
  ReadDialEdits;
  SaveSettings;
  FSettingsPanel.Visible := False;
  // pedal set may have changed
  FTouchPedals := [];
  FMousePedals := [];
  FPressed := [];
  layPadsResize(layPads);
  UpdatePads;
  ResetTree;
end;

{ ---- look ---- }

procedure TfrmMain.StyleLabel(L: TLabel; Size: Single; Color: TAlphaColor;
  Bold: Boolean; Align: TTextAlign);
begin
  L.StyledSettings := L.StyledSettings - [TStyledSetting.Size,
    TStyledSetting.FontColor, TStyledSetting.Style];
  L.TextSettings.Font.Size := Size;
  L.TextSettings.FontColor := Color;
  if Bold then
    L.TextSettings.Font.Style := [TFontStyle.fsBold]
  else
    L.TextSettings.Font.Style := [];
  L.TextSettings.HorzAlign := Align;
  L.HitTest := False;
end;

procedure TfrmMain.ApplyLook;
begin
  Fill.Kind := TBrushKind.Solid;
  Fill.Color := clrBackground;
{$IFDEF IOS}
  // Keep clear of the notch and the home indicator
  Padding.Top := 44;
  Padding.Bottom := 20;
{$ENDIF}

  StyleLabel(lblReaction, 48, clrText, True, TTextAlign.Center);
  StyleLabel(lblVerdict, 20, clrSubtle, True, TTextAlign.Center);
  StyleLabel(lblStats, 14, clrSubtle, False, TTextAlign.Center);
  StyleLabel(lblHistoryTitle, 14, clrSubtle, True, TTextAlign.Center);
  StyleLabel(lblHistory, 14, clrText, False, TTextAlign.Leading);
  lblHistory.TextSettings.VertAlign := TTextAlign.Leading;
  lblHistory.WordWrap := True;
  StyleLabel(lblHint, 14, clrSubtle, True, TTextAlign.Center);

  rectHistory.Fill.Kind := TBrushKind.Solid;
  rectHistory.Fill.Color := clrPanel;
  rectHistory.Stroke.Kind := TBrushKind.None;
  FitPanels;
end;

procedure TfrmMain.FitPanels;
var
  KbPad: TRectF;
begin
  // The full-screen panels (Settings, Car, time slip) cover the whole form,
  // which ignores the form's Padding, so give them the same padding to keep
  // their buttons clear of the status bar and the Android navigation bar.
  // While the on-screen keyboard is up the Settings and Car screens also
  // stop above it, so the box being typed in can be scrolled into view.
  KbPad := Padding.Rect;
  KbPad.Bottom := Max(KbPad.Bottom, FKeyboardH);
  if FSettingsPanel <> nil then
    FSettingsPanel.Padding.Rect := KbPad;
  if FCarPanel <> nil then
    FCarPanel.Padding.Rect := KbPad;
  if FSlipPanel <> nil then
    FSlipPanel.Padding.Rect := Padding.Rect;
  if FAllPanel <> nil then
    FAllPanel.Padding.Rect := Padding.Rect;
  if FDialogPanel <> nil then
    FDialogPanel.Padding.Rect := Padding.Rect;
end;

function TfrmMain.MakeButton(AParent: TFmxObject; const AText: string;
  AColor: TAlphaColor; AOnClick: TNotifyEvent): TTapButton;
begin
  Result := TTapButton.Create(Self);
  Result.Parent := AParent;
  Result.Text := AText;
  Result.Color := AColor;
  Result.OnClick := AOnClick;
end;

procedure TfrmMain.CreateButtons;
var
  Gear: TPaintBox;
begin
  btnStart := MakeButton(layButtons, 'Start', clrBtnStart, btnStartClick);
  btnStop := MakeButton(layButtons, 'Stop', clrBtnStop, btnStopClick);
  // Settings: a gear icon, no text, in the old Reset slot
  btnSettings := MakeButton(layButtons, '', clrBtnSettings, btnSettingsClick);
  Gear := TPaintBox.Create(Self);
  Gear.Parent := btnSettings;
  Gear.Align := TAlignLayout.Client;
  Gear.HitTest := False;
  Gear.OnPaint := GearPaint;
  btnClear := MakeButton(layButtons, 'Clear', clrBtnClear, btnClearClick);
  layButtonsResize(layButtons);
end;

procedure TfrmMain.GearPaint(Sender: TObject; Canvas: TCanvas);
const
  Teeth = 8;
var
  Box: TPaintBox;
  C: TPointF;
  ROut, RIn, RHole, A, Step: Single;
  Path: TPathData;
  K: Integer;

  function At(Radius, Deg: Single): TPointF;
  begin
    Result := PointF(C.X + Radius * Cos(DegToRad(Deg)),
      C.Y + Radius * Sin(DegToRad(Deg)));
  end;

begin
  // a simple white gear: 8 square-ish teeth round a ring, with a hole in
  // the middle filled in the button's own colour
  Box := TPaintBox(Sender);
  C := PointF(Box.Width / 2, Box.Height / 2);
  ROut := Min(Box.Width, Box.Height) * 0.34;
  RIn := ROut * 0.76;
  RHole := ROut * 0.34;
  Step := 360 / Teeth;
  Path := TPathData.Create;
  try
    for K := 0 to Teeth - 1 do
    begin
      A := K * Step;
      if K = 0 then
        Path.MoveTo(At(RIn, A - Step * 0.36))
      else
        Path.LineTo(At(RIn, A - Step * 0.36));
      Path.LineTo(At(ROut, A - Step * 0.2));
      Path.LineTo(At(ROut, A + Step * 0.2));
      Path.LineTo(At(RIn, A + Step * 0.36));
    end;
    Path.ClosePath;
    Canvas.Fill.Kind := TBrushKind.Solid;
    Canvas.Fill.Color := clrText;
    Canvas.FillPath(Path, 1);
  finally
    Path.Free;
  end;
  if Box.Parent is TTapButton then
    Canvas.Fill.Color := TTapButton(Box.Parent).Fill.Color
  else
    Canvas.Fill.Color := clrBackground;
  Canvas.FillEllipse(RectF(C.X - RHole, C.Y - RHole, C.X + RHole, C.Y + RHole), 1);
end;

procedure TfrmMain.layButtonsResize(Sender: TObject);
const
  Edge = 4;
  Gap = 8;
var
  W: Single;
  I: Integer;
  B: TTapButton;
begin
  // can fire while the form is still loading, before the buttons exist
  if btnClear = nil then
    Exit;
  // the layout already has a 4 px margin each side, so the outer buttons
  // line up with the 8 px margin of everything above
  W := (layButtons.Width - 2 * Edge - 3 * Gap) / 4;
  for I := 0 to 3 do
  begin
    case I of
      0: B := btnStart;
      1: B := btnStop;
      2: B := btnSettings;
    else
      B := btnClear;
    end;
    B.SetBounds(Edge + I * (W + Gap), 0, W, layButtons.Height);
  end;
end;

procedure TfrmMain.SetVerdict(const Text: string; Color: TAlphaColor);
begin
  lblVerdict.Text := Text;
  lblVerdict.TextSettings.FontColor := Color;
end;

{ ---- running the tree ---- }

procedure TfrmMain.ResetTree;
var
  Lane: Integer;
begin
  tmrTree.Enabled := False;
  FPhase := tpIdle;
  FRunning := False;
  FRedLit := False;
  FUserLaunched := False;
  FRaceDone := False;
  FWinLane := -1;
  FResultIdx := -1;
  FRuns[0].Abort;
  FRuns[1].Abort;
  if FSlipPanel <> nil then
    FSlipPanel.Visible := False;
  FBogged := False;
  FRpm := IdleRpm;
  FEngineOn := True;
  FStallSinceMs := 0;
  UpdateRevs(0);
  for Lane := 0 to 1 do
  begin
    FCars[Lane] := Default(TCar);
    FCars[Lane].Pos := CarStartIn;
  end;
  lblReaction.Text := '-.---';
  lblReaction.TextSettings.FontColor := clrText;
  SetVerdict('Press START to stage', clrSubtle);
  btnSettings.Enabled := True;
  UpdateSettingsTexts;
  UpdateHint;
  pbTree.Repaint;
end;

procedure TfrmMain.StartRun;
begin
  if OverlayOpen then
    Exit;
  // a new run in the middle of one: the old one goes in the history as stopped
  if FRunning and (FUserLaunched or (FPhase in [tpWaiting, tpCountdown, tpGreen])) then
    RecordEarlyEnd(eeStopped);
  ResetTree;
  FRunning := True;
  FPhase := tpStaging;
  btnSettings.Enabled := False;
  // the other car starts rolling a moment later
  FCars[OppLane].RollAtMs := NowMs + 300;
  FLastTickMs := NowMs;
  SetVerdict('Staging...', clrSubtle);
  UpdateHint;
  tmrTree.Enabled := True;
  pbTree.Repaint;
end;

procedure TfrmMain.StopRun(const Msg: string);
begin
  tmrTree.Enabled := False;
  FPhase := tpIdle;
  FRunning := False;
  btnSettings.Enabled := True;
  SetVerdict(Msg, clrSubtle);
  UpdateHint;
  pbTree.Repaint;
end;

procedure TfrmMain.MoveCars(T, Dt: Double);
const
  AutoRollIn: Double = 40.0;   // fast roll-in speed, in/s
  CreepIn: Double = 4.0;       // creeping speed near the beams, in/s
  MinSpeed: Double = 2.0;
var
  Lane: Integer;
  Auto: Boolean;
  Gap, Step: Double;
begin
  for Lane := 0 to 1 do
  begin
    if FCars[Lane].Launched then
    begin
      // the car model, up to now; the other lane's driver keeps it pinned
      FRuns[Lane].Advance((T - FCars[Lane].RunStartMs) / 1000,
        (Lane <> FUserLane) or ThrottleOpen);
      FCars[Lane].Pos := FCars[Lane].LaunchPos + FRuns[Lane].Distance * InchesPerM;
      Continue;
    end;

    if FPhase <> tpStaging then
      Continue;

    Auto := (Lane = OppLane) or (FStageMode = smAuto);
    if Auto then
    begin
      // the opponent waits a moment before it rolls in
      if (Lane = OppLane) and (T < FCars[Lane].RollAtMs) then
        Continue;
      Gap := AutoStageIn - FCars[Lane].Pos;
      if Gap > 0.05 then
      begin
        // fast roll-in, slowing to a creep near the beams
        Step := EnsureRange(Gap * 1.5, MinSpeed, AutoRollIn) * Dt;
        FCars[Lane].Pos := Min(AutoStageIn, FCars[Lane].Pos + Step);
      end
      else
        FCars[Lane].Pos := AutoStageIn;
    end
    else if not CarHeld(FPressed) then
    begin
      // manual staging: off the brake the car idles forward
      if FCars[Lane].Pos < -12 then
        FCars[Lane].Pos := FCars[Lane].Pos + AutoRollIn * Dt
      else
        FCars[Lane].Pos := FCars[Lane].Pos + CreepIn * Dt;
    end;
  end;
end;

procedure TfrmMain.tmrTreeTimer(Sender: TObject);
var
  T, Dt: Double;
  Opp: Integer;
begin
  T := NowMs;
  Dt := Min((T - FLastTickMs) / 1000, 0.1);
  FLastTickMs := T;
  Opp := OppLane;

  // A lift that no later touch event has explained: assume every finger
  // listed with it came up (all fingers lifted together).
  if FPendingUp and (T - FPendingUpMs > 250) then
  begin
    FPendingUp := False;
    FTouchPedals := FTouchPedals - FPendingUnder;
    PedalsChanged(FPendingUpMs);
  end;

  // Manual gearbox: on the brake with the clutch out the engine stalls.
  // A short grace lets the fingers land one after the other.
  if (EffTrans = trManual) and not FUserLaunched
    and (pdBrake in FPressed) and not (pdClutch in FPressed) then
  begin
    if FStallSinceMs = 0 then
      FStallSinceMs := T
    else if T - FStallSinceMs > StallGraceMs then
    begin
      Stall('clutch out on the brake');
      Exit;
    end;
  end
  else
    FStallSinceMs := 0;

  MoveCars(T, Dt);

  case FPhase of
    tpStaging:
      begin
        if FCars[FUserLane].Pos >= TooFarIn then
        begin
          FRedLit := True;
          RecordEarlyEnd(eeTooFar);
          StopRun('TOO FAR FORWARD - red light');
          lblVerdict.TextSettings.FontColor := clrRed;
          Exit;
        end;
        if StageLit(FUserLane) and not PreStageLit(FUserLane) then
          SetVerdict('Deep staged', clrAmber)
        else if StageLit(FUserLane) then
          SetVerdict('Staged', clrSubtle)
        else if PreStageLit(FUserLane) then
          SetVerdict('Pre-staged', clrSubtle);
        // the tree starts once both lanes are staged and you are holding
        // the car ready to go
        if StageLit(FUserLane) and CarReady(FPressed)
          and ((FStageMode = smManual) or (FCars[FUserLane].Pos >= AutoStageIn))
          and StageLit(Opp) and (FCars[Opp].Pos >= AutoStageIn) then
        begin
          FPhase := tpWaiting;
          FCountdownMs := T + StartDelayMinMs[FStartDelay]
            + Random(StartDelayRandMs[FStartDelay]);
          // handicap: the faster car's tree is held back
          FLaneStartMs[FUserLane] := FCountdownMs + HandicapDelayMs(FUserLane);
          FLaneStartMs[Opp] := FCountdownMs + HandicapDelayMs(Opp);
          FCars[Opp].LaunchAtMs := GreenDueMs(Opp) + 40 + Random(200);
          if FHandicap then
          begin
            if HandicapDelayMs(FUserLane) > 0 then
              SetVerdict(Format('You start %s s after the other lane',
                [FormatSecs(HandicapDelayMs(FUserLane))]), clrSubtle)
            else if HandicapDelayMs(Opp) > 0 then
              SetVerdict(Format('You start %s s before the other lane',
                [FormatSecs(HandicapDelayMs(Opp))]), clrSubtle)
            else
              SetVerdict('Same dial-in: both trees together', clrSubtle);
          end;
        end;
        UpdateHint;
      end;
    tpWaiting:
      if T >= FCountdownMs then
        FPhase := tpCountdown;
    tpCountdown:
      if T >= LastGreenMs then
        FPhase := tpGreen;
  end;

  // Reaction time mode: the run is over once you have left and your green
  // is due (a red light still sees the rest of the tree come down)
  if (FRunMode = rmReaction) and FUserLaunched
    and (T >= GreenDueMs(FUserLane)) then
  begin
    FRaceDone := True;
    tmrTree.Enabled := False;
    FRunning := False;
    FPhase := tpGreen;
    btnSettings.Enabled := True;
    UpdateHint;
    pbTree.Repaint;
    Exit;
  end;

  // the other lane leaves on its own green (with a handicap that can come
  // before yours), timed from when it was due to go rather than this tick
  if (FPhase in [tpCountdown, tpGreen]) and not FCars[Opp].Launched
    and (T >= FCars[Opp].LaunchAtMs) then
  begin
    FCars[Opp].Launched := True;
    FCars[Opp].LaunchPos := FCars[Opp].Pos;
    FCars[Opp].RunStartMs := FCars[Opp].LaunchAtMs;
    FRuns[Opp].Start(FCar, EffTrans = trManual, FSurface, FRaceLength,
      FCar.LaunchRpm);
  end;

  // the race is over once both cars have finished (or given up)
  if FUserLaunched and FCars[Opp].Launched and not FRaceDone
    and (FRuns[FUserLane].State <> rsRunning)
    and (FRuns[Opp].State <> rsRunning) then
  begin
    FinishRace;
    Exit;
  end;

  pbTree.Repaint;
end;

procedure TfrmMain.Stall(const Why: string);
begin
  if FRunning then
    RecordEarlyEnd(eeStalled);
  FRpm := 0;
  FEngineOn := False;
  UpdateRevs(0);
  StopRun('STALLED - ' + Why);
  lblReaction.Text := 'STALL';
  lblReaction.TextSettings.FontColor := clrRed;
  lblVerdict.TextSettings.FontColor := clrRed;
  lblHint.Text := 'Press START to try again';
end;

procedure TfrmMain.RevTimerTick(Sender: TObject);
var
  T: Double;
begin
  T := NowMs;
  UpdateRevs(Min((T - FRevLastMs) / 1000, 0.1));
  FRevLastMs := T;
end;

procedure TfrmMain.UpdateRevs(Dt: Double);
var
  Target: Double;
  H: Single;
  GearText: string;
begin
  if (FRevFill = nil) or (FPads[pdThrottle] = nil) then
    Exit;
  // the engine runs unless it has stalled; it revs whenever the throttle
  // is held and drops back to idle when it is let go, run or no run
  if FEngineOn then
  begin
    if FUserLaunched and (FRuns[FUserLane].State = rsRunning) then
      // on the run the car model says what the engine is doing
      FRpm := FRuns[FUserLane].EngineRpm
    else
    begin
      if not (pdThrottle in FPressed) then
        Target := IdleRpm
      else if FRunning and not FUserLaunched then
      begin
        // staged: a manual holds its launch revs (two-step), an automatic
        // on the brake only revs to its stall speed
        if EffTrans = trManual then
          Target := FCar.LaunchRpm
        else
          Target := FCar.StallRpm;
      end
      else
        Target := FCar.RevLimit;
      if FRpm < Target then
        FRpm := Min(Target, FRpm + RevUpRate * Dt)
      else
        FRpm := Max(Target, FRpm - RevDownRate * Dt);
    end;
  end;
  H := FPads[pdThrottle].Height * EnsureRange(FRpm / (FCar.RevLimit + 1000), 0.0, 1.0);
  FRevFill.SetBounds(0, FPads[pdThrottle].Height - H,
    FPads[pdThrottle].Width, H);
  if FRpm >= FCar.RevLimit - 200 then
    FRevFill.Fill.Color := TAlphaColor($66FF5252)  // on the limiter
  else
    FRevFill.Fill.Color := TAlphaColor($55FFFFFF);
  if FRpm <= 0 then
    FPadLabels[pdThrottle].Text := PedalNames[pdThrottle] + sLineBreak + 'engine off'
  else
  begin
    // current gear: the car model's gear on the run (Manual or Auto both
    // shift up on their own), first gear while staged, neutral otherwise
    if FUserLaunched and (FRuns[FUserLane].State = rsRunning) then
      GearText := IntToStr(FRuns[FUserLane].Gear)
    else if FRunning and not FUserLaunched then
      GearText := '1'
    else
      GearText := 'N';
    FPadLabels[pdThrottle].Text := PedalNames[pdThrottle] + sLineBreak +
      Format('%drpm (%s)', [Round(FRpm / 100) * 100, GearText]);
  end;
end;

procedure TfrmMain.Launch(ReleaseMs: Double);
var
  R: TRunResult;
  LaunchRpm: Double;
begin
  if not FRunning or FUserLaunched then
    Exit;

  FUserLaunched := True;
  FCars[FUserLane].Launched := True;
  FCars[FUserLane].LaunchPos := FCars[FUserLane].Pos;
  FCars[FUserLane].RunStartMs := ReleaseMs;
  FBogged := not ThrottleOpen;
  // a manual launches on the revs you are holding (idle if none)
  if EffThrottle = thManual then
    LaunchRpm := FRpm
  else
    LaunchRpm := FCar.LaunchRpm;
  FRuns[FUserLane].Start(FCar, EffTrans = trManual, FSurface, FRaceLength,
    LaunchRpm);

  R := Default(TRunResult);
  R.When := Now;
  R.Launched := True;
  R.RaceLength := FRaceLength;
  R.Mode := FTreeMode;
  R.BeforeTree := ReleaseMs < FLaneStartMs[FUserLane];
  R.ReactionMs := ReleaseMs - GreenDueMs(FUserLane);
  R.Foul := R.ReactionMs < 0;
  R.Bogged := FBogged;
  // win or lose is decided at the finish line, see FinishRace
  R.Handicap := FHandicap;
  R.RunMode := FRunMode;

  // A red light lights your red bulb; the tree carries on for the other lane
  if R.Foul then
    FRedLit := True;

  FResults.Add(R);
  FResultIdx := FResults.Count - 1;
  SaveHistory;
  ShowResult(R);
  UpdateStats;
  UpdateHint;
  pbTree.Repaint;
end;

procedure TfrmMain.FinishRace;
var
  R: TRunResult;
  Opp: Integer;
  UserDone, OppDone: Boolean;
  UserAt, OppAt, Margin, UserUnder, OppUnder: Double;
  UserBO, OppBO: Boolean;
  Verdict: string;
  Color: TAlphaColor;
begin
  FRaceDone := True;
  tmrTree.Enabled := False;
  FRunning := False;
  btnSettings.Enabled := True;
  if FResultIdx < 0 then
    Exit;

  Opp := OppLane;
  UserDone := FRuns[FUserLane].State = rsFinished;
  OppDone := FRuns[Opp].State = rsFinished;
  R := FResults[FResultIdx];
  R.Finished := UserDone;
  R.ET := FRuns[FUserLane].ET;
  R.TrapSpeed := FRuns[FUserLane].TrapSpeed;
  R.OppReactionMs := FCars[Opp].LaunchAtMs - GreenDueMs(Opp);
  R.OppET := FRuns[Opp].ET;

  // First to the finish line wins. That's reaction time + elapsed time,
  // plus the head start with a handicap (each lane's tree has its own
  // start). A red light loses.
  UserAt := FCars[FUserLane].RunStartMs + FRuns[FUserLane].FinishTime * 1000;
  OppAt := FCars[Opp].RunStartMs + FRuns[Opp].FinishTime * 1000;
  Margin := Abs(UserAt - OppAt);

  // Handicap: running quicker than your dial-in is a "break out" and loses.
  // If both break out, the one who broke out by less wins.
  UserUnder := FYourDial / 100 - R.ET;
  OppUnder := FOtherDial / 100 - R.OppET;
  UserBO := FHandicap and UserDone and (UserUnder > 0);
  OppBO := FHandicap and OppDone and (OppUnder > 0);
  R.BrokeOut := UserBO;

  if R.Foul then
    R.Outcome := ocLoss
  else if not UserDone then
  begin
    if OppDone then R.Outcome := ocLoss else R.Outcome := ocNone;
  end
  else if not OppDone then
    R.Outcome := ocWin
  else if UserBO and OppBO then
  begin
    if Abs(UserUnder - OppUnder) < 0.00005 then
      R.Outcome := ocTie
    else if UserUnder < OppUnder then
      R.Outcome := ocWin
    else
      R.Outcome := ocLoss;
  end
  else if UserBO then
    R.Outcome := ocLoss
  else if OppBO then
    R.Outcome := ocWin
  else if Margin < 0.05 then
    R.Outcome := ocTie
  else if UserAt < OppAt then
    R.Outcome := ocWin
  else
    R.Outcome := ocLoss;

  case R.Outcome of
    ocWin:
      begin
        FWinLane := FUserLane;
        if OppBO then
          Verdict := 'YOU WIN - the other lane broke out'
        else if OppDone then
          Verdict := Format('YOU WIN by %s s', [FormatSecs(Margin)])
        else
          Verdict := 'YOU WIN';
        Color := clrGreen;
      end;
    ocLoss:
      begin
        FWinLane := Opp;
        if R.Foul then
          Verdict := 'RED LIGHT - you lose'
        else if not UserDone then
          Verdict := 'Did not finish - you lose'
        else if UserBO then
          Verdict := Format('BROKE OUT - %s on a %s dial-in',
            [FormatET(R.ET), FormatDial(FYourDial)])
        else
          Verdict := Format('Beaten by %s s', [FormatSecs(Margin)]);
        Color := clrRed;
        if not R.Foul and UserDone and not UserBO then
          Color := clrAmber;
      end;
    ocTie:
      begin
        FWinLane := 2;
        Verdict := 'DEAD HEAT!';
        Color := clrAmber;
      end;
  else
    begin
      FWinLane := -1;
      Verdict := 'Neither car finished';
      Color := clrSubtle;
    end;
  end;

  // the time slip goes with the run and is stored with it in the history
  // file straight away (the Save button on the slip just shows "Saved")
  R.Slip := BuildSlip(R, Verdict, Color);
  R.SlipKept := True;
  FResults[FResultIdx] := R;
  SaveHistory;

  SetVerdict(Verdict, Color);
  UpdateStats;
  UpdateHint;
  pbTree.Repaint;
  ShowSlip(FResultIdx);
end;

procedure TfrmMain.ShowResult(const R: TRunResult);
var
  Verdict: string;
  Color: TAlphaColor;
begin
  lblReaction.Text := FormatSecs(R.ReactionMs);
  if R.Foul then
  begin
    if R.BeforeTree then
      Verdict := 'RED LIGHT - went before the tree'
    else
      Verdict := 'RED LIGHT';
    Color := clrRed;
  end
  else
  begin
    Color := clrGreen;
    if R.ReactionMs < 10 then
      Verdict := 'PERFECT LIGHT!'
    else if R.ReactionMs < 50 then
      Verdict := 'Great light'
    else if R.ReactionMs < 100 then
      Verdict := 'Good light'
    else if R.ReactionMs < 200 then
    begin
      Verdict := 'A bit late';
      Color := clrAmber;
    end
    else
    begin
      Verdict := 'Asleep on the tree';
      Color := clrAmber;
    end;
  end;
  if R.Bogged then
    Verdict := Verdict + ' - bogged, no throttle';
  lblReaction.TextSettings.FontColor := Color;
  SetVerdict(Verdict, Color);
end;

procedure TfrmMain.UpdateHint;
var
  Need: string;
begin
  if EffTrans = trManual then
    Need := 'hold the CLUTCH in'
  else
    Need := 'hold BRAKE';

  if not FRunning then
  begin
    if FUserLaunched then
      lblHint.Text := 'START for another run'
    else
      lblHint.Text := 'Press START';
  end
  else if FUserLaunched then
  begin
    if (EffThrottle = thManual) and not ThrottleOpen then
      lblHint.Text := 'Hold THROTTLE!'
    else
      lblHint.Text := '';
  end
  else if (EffTrans = trManual) and (pdBrake in FPressed)
    and not (pdClutch in FPressed) then
    lblHint.Text := 'CLUTCH in or you will stall!'
  else if FPhase = tpStaging then
  begin
    if (FStageMode = smManual) and not StageLit(FUserLane) then
      lblHint.Text := 'Ease off the brake to creep in'
    else if not CarReady(FPressed) then
      lblHint.Text := 'Staged: ' + Need
    else
      lblHint.Text := 'Waiting for the other lane';
  end
  else if EffTrans = trManual then
  begin
    if (pdBrake in FPressed) and (EffThrottle = thManual) then
      lblHint.Text := 'Brake off, foot on the THROTTLE'
    else if pdBrake in FPressed then
      lblHint.Text := 'Brake off, drop the CLUTCH on green'
    else if (EffThrottle = thManual) and not ThrottleOpen then
      lblHint.Text := 'Hold THROTTLE, drop the CLUTCH on green'
    else
      lblHint.Text := 'Drop the CLUTCH to launch';
  end
  else if (EffThrottle = thManual) and not ThrottleOpen then
    lblHint.Text := 'Hold THROTTLE, release BRAKE on green'
  else
    lblHint.Text := 'Release BRAKE to launch';
end;

procedure TfrmMain.UpdateStats;
var
  Good, Fouls: Integer;
  Sum, Best: Double;
  R: TRunResult;
begin
  Good := 0;
  Fouls := 0;
  Sum := 0;
  Best := MaxDouble;
  for R in FResults do
    if R.Foul then
      Inc(Fouls)
    else if R.Launched then
    begin
      Inc(Good);
      Sum := Sum + R.ReactionMs;
      Best := Min(Best, R.ReactionMs);
    end;

  if Good > 0 then
    lblStats.Text := Format('Runs %d   Best %s   Avg %s   Red %d',
      [FResults.Count, FormatSecs(Best), FormatSecs(Sum / Good), Fouls])
  else
    lblStats.Text := Format('Runs %d   Best -.---   Avg -.---   Red %d',
      [FResults.Count, Fouls]);

  // the history box (latest runs) and, if it is open, the list of all runs
  RefreshHistoryBox;
  if (FAllPanel <> nil) and FAllPanel.Visible then
    RefreshAllList;
end;

procedure TfrmMain.btnStartClick(Sender: TObject);
begin
  StartRun;
end;

procedure TfrmMain.btnStopClick(Sender: TObject);
begin
  // Stop ends a run; pressed again (or when idle) it resets the tree,
  // which used to be the Reset button's job
  if FRunning then
  begin
    // once the tree has started (or you have left) the run is kept in the
    // history as stopped
    if FUserLaunched or (FPhase in [tpWaiting, tpCountdown, tpGreen]) then
      RecordEarlyEnd(eeStopped);
    StopRun('Stopped');
  end
  else
    ResetTree;
end;

procedure TfrmMain.btnClearClick(Sender: TObject);
begin
  if FRunning or OverlayOpen then
    Exit;
  if FResults.Count = 0 then
  begin
    ResetTree;
    Exit;
  end;
  // the history is kept between app starts, so ask first
  ShowDialog('Clear history?',
    Format('Delete all %d runs and any saved time slips? This cannot be undone.',
    [FResults.Count]), 'Clear', 'Cancel', clrBtnStop,
    procedure
    begin
      FResults.Clear;
      SaveHistory; // deletes the file
      ResetTree;
      UpdateStats;
    end);
end;

procedure TfrmMain.pbTreePaint(Sender: TObject; Canvas: TCanvas);
const
  Rows = 7;        // pre-stage, stage, amber x3, green, red
  LabelH = 22;
  TrackFrac = 0.30; // share of the height used for the staging view
  ViewBackIn = -36; // track window, inches relative to the pre-stage beam
  ViewFwdIn = 22;
var
  W, H, TreeH, RowH, R, SmallR, TrackTop, TrackBottom, Scale, LaneW: Single;
  LaneX: array[0..1] of Single;
  Lane, I: Integer;
  T: Double;
  State: TCanvasSaveState;

  function RowY(Row: Integer): Single;
  begin
    Result := LabelH + 6 + RowH * (Row + 0.5);
  end;

  function InchY(Inches: Double): Single;
  begin
    Result := TrackBottom - (Inches - ViewBackIn) * Scale;
  end;

  procedure Bulb(CX, CY, Radius: Single; Color: TAlphaColor; Lit: Boolean);
  begin
    Canvas.Fill.Kind := TBrushKind.Solid;
    if Lit then
    begin
      // soft glow, then the lens, then a highlight
      Canvas.Fill.Color := Color;
      Canvas.FillEllipse(RectF(CX - Radius * 1.6, CY - Radius * 1.6,
        CX + Radius * 1.6, CY + Radius * 1.6), 0.12);
      Canvas.FillEllipse(RectF(CX - Radius * 1.25, CY - Radius * 1.25,
        CX + Radius * 1.25, CY + Radius * 1.25), 0.25);
      Canvas.FillEllipse(RectF(CX - Radius, CY - Radius,
        CX + Radius, CY + Radius), 1);
      Canvas.Fill.Color := TAlphaColors.White;
      Canvas.FillEllipse(RectF(CX - Radius * 0.55, CY - Radius * 0.6,
        CX - Radius * 0.05, CY - Radius * 0.15), 0.55);
    end
    else
    begin
      Canvas.Fill.Color := DimColor(Color, 0.16);
      Canvas.FillEllipse(RectF(CX - Radius, CY - Radius,
        CX + Radius, CY + Radius), 1);
    end;
    Canvas.Stroke.Kind := TBrushKind.Solid;
    Canvas.Stroke.Color := clrRim;
    Canvas.Stroke.Thickness := Max(2.0, Radius * 0.12);
    Canvas.DrawEllipse(RectF(CX - Radius, CY - Radius,
      CX + Radius, CY + Radius), 1);
  end;

  procedure LabelText(const ARect: TRectF; const S: string; Color: TAlphaColor;
    Size: Single);
  begin
    Canvas.Font.Size := Size;
    Canvas.Font.Style := [TFontStyle.fsBold];
    Canvas.Fill.Kind := TBrushKind.Solid;
    Canvas.Fill.Color := Color;
    Canvas.FillText(ARect, S, False, 1, [], TTextAlign.Center, TTextAlign.Center);
  end;

  procedure DrawCar(CX: Single; Pos: Double; Body: TAlphaColor);
  var
    FrontY, HalfW, TyreW, TyreL: Single;
  begin
    // top-down view, car pointing up the track; Pos is the front tyre edge
    FrontY := InchY(Pos);
    HalfW := LaneW * 0.30;
    TyreW := HalfW * 0.35;
    TyreL := 26 * Scale;
    Canvas.Fill.Kind := TBrushKind.Solid;
    // nose ahead of the front tyres, body running back off the view
    Canvas.Fill.Color := Body;
    Canvas.FillRect(RectF(CX - HalfW * 0.45, FrontY - 14 * Scale,
      CX + HalfW * 0.45, FrontY + 200 * Scale), HalfW * 0.3, HalfW * 0.3,
      AllCorners, 1);
    Canvas.FillRect(RectF(CX - HalfW * 0.75, FrontY + TyreL * 0.5,
      CX + HalfW * 0.75, FrontY + 200 * Scale), 4, 4, AllCorners, 1);
    // front tyres
    Canvas.Fill.Color := TAlphaColor($FF0A0A0A);
    Canvas.FillRect(RectF(CX - HalfW, FrontY, CX - HalfW + TyreW, FrontY + TyreL),
      2, 2, AllCorners, 1);
    Canvas.FillRect(RectF(CX + HalfW - TyreW, FrontY, CX + HalfW, FrontY + TyreL),
      2, 2, AllCorners, 1);
  end;

  procedure Beam(CX: Single; Inches: Double; Lit: Boolean; const Name: string;
    ShowName, NameAbove: Boolean);
  const
    NameH = 13;
  var
    Y: Single;
  begin
    Y := InchY(Inches);
    Canvas.Stroke.Kind := TBrushKind.Solid;
    if Lit then
      Canvas.Stroke.Color := clrStage
    else
      Canvas.Stroke.Color := TAlphaColor($FF8A8A8A);
    Canvas.Stroke.Thickness := 2;
    Canvas.DrawLine(PointF(CX - LaneW * 0.48, Y), PointF(CX + LaneW * 0.48, Y), 1);
    // The two beams are only 7 inches apart, which can be closer than a line
    // of text on a phone, so STAGE sits above its beam and PRE below its own.
    if ShowName then
      if NameAbove then
        LabelText(RectF(0, Y - NameH - 1, CX - LaneW * 0.48 - 2, Y - 1), Name, clrSubtle, 9)
      else
        LabelText(RectF(0, Y + 1, CX - LaneW * 0.48 - 2, Y + NameH + 1), Name, clrSubtle, 9);
  end;

  procedure DrawTrack;
  const
    TopGap = 16;    // lane readouts above the finish line
    BottomGap = 6;
  var
    FinishM, MScale, StartY, Y, CarH, D: Double;
    Sp: TSplit;
    Ln: Integer;
    Txt: string;

    function MetreY(M: Double): Single;
    begin
      Result := StartY - EnsureRange(M, 0.0, FinishM) * MScale;
    end;

  begin
    FinishM := SplitM[RaceSplit[FRaceLength]];
    StartY := TrackBottom - BottomGap;
    MScale := (StartY - TrackTop - TopGap) / FinishM;
    CarH := LaneW * 0.25;
    if CarH < 6 then
      CarH := 6
    else if CarH > 14 then
      CarH := 14;
    for Ln := 0 to 1 do
    begin
      Canvas.Fill.Kind := TBrushKind.Solid;
      Canvas.Fill.Color := clrTrack;
      Canvas.FillRect(RectF(LaneX[Ln] - LaneW * 0.5, TrackTop + TopGap,
        LaneX[Ln] + LaneW * 0.5, TrackBottom), 0, 0, AllCorners, 1);
      // timing marks, then the start and finish lines
      Canvas.Stroke.Kind := TBrushKind.Solid;
      Canvas.Stroke.Thickness := 1;
      Canvas.Stroke.Color := TAlphaColor($FF6A6A6A);
      for Sp := Low(TSplit) to Pred(RaceSplit[FRaceLength]) do
      begin
        Y := MetreY(SplitM[Sp]);
        Canvas.DrawLine(PointF(LaneX[Ln] - LaneW * 0.5, Y),
          PointF(LaneX[Ln] + LaneW * 0.5, Y), 1);
      end;
      Canvas.Stroke.Color := TAlphaColors.White;
      Canvas.Stroke.Thickness := 3;
      Canvas.DrawLine(PointF(LaneX[Ln] - LaneW * 0.5, MetreY(FinishM)),
        PointF(LaneX[Ln] + LaneW * 0.5, MetreY(FinishM)), 1);
      Canvas.Stroke.Thickness := 2;
      Canvas.DrawLine(PointF(LaneX[Ln] - LaneW * 0.5, StartY),
        PointF(LaneX[Ln] + LaneW * 0.5, StartY), 1);

      // the car: its nose at the distance it has covered
      D := 0;
      if FCars[Ln].Launched then
        D := FRuns[Ln].DistFromLine;
      Y := MetreY(D);
      Canvas.Fill.Kind := TBrushKind.Solid;
      if Ln = FUserLane then
        Canvas.Fill.Color := clrYou
      else
        Canvas.Fill.Color := clrOpponent;
      Canvas.FillRect(RectF(LaneX[Ln] - LaneW * 0.2, Y, LaneX[Ln] + LaneW * 0.2,
        Y + CarH * 1.6), 3, 3, AllCorners, 1);

      // above the lane: speed on the way, the elapsed time at the end
      if FRuns[Ln].State = rsFinished then
        Txt := FormatET(FRuns[Ln].ET)
      else if FCars[Ln].Launched then
        Txt := SpeedText(FRuns[Ln].Speed)
      else
        Txt := '';
      LabelText(RectF(LaneX[Ln] - LaneW * 0.5, TrackTop, LaneX[Ln] + LaneW * 0.5,
        TrackTop + TopGap), Txt, clrText, 11);
    end;
    LabelText(RectF(0, TrackTop + TopGap - 2, LaneX[0] - LaneW * 0.5,
      TrackTop + TopGap + 12), RaceLengthNames[FRaceLength], clrSubtle, 9);
  end;

begin
  W := pbTree.Width;
  H := pbTree.Height;
  if (W < 40) or (H < 80) then
    Exit;
  T := NowMs;

  TreeH := H * (1 - TrackFrac);
  RowH := (TreeH - LabelH - 12) / Rows;
  LaneX[0] := W * 0.31;
  LaneX[1] := W * 0.69;
  LaneW := W * 0.36;
  R := Min(W * 0.13, RowH * 0.42);
  SmallR := R * 0.42;

  // ----- tree -----
  Canvas.Fill.Kind := TBrushKind.Solid;
  Canvas.Fill.Color := clrHousing;
  Canvas.FillRect(RectF(W * 0.5 - 6, LabelH, W * 0.5 + 6, TreeH), 0, 0,
    AllCorners, 1);

  for Lane := 0 to 1 do
  begin
    // lane label: YOU in blue over your lane, the win light once decided.
    // Each label is centred on its lane and as wide as the space allows
    // (0.19 W either side reaches the middle); a rect sized from the bulb
    // radius clipped OTHER LANE on phones.
    if (FWinLane = Lane) or (FWinLane = 2) then
    begin
      Canvas.Fill.Kind := TBrushKind.Solid;
      Canvas.Fill.Color := clrStage;
      Canvas.FillRect(RectF(LaneX[Lane] - R * 1.6, 1, LaneX[Lane] + R * 1.6,
        LabelH - 1), 6, 6, AllCorners, 0.9);
      if FWinLane = 2 then
        LabelText(RectF(LaneX[Lane] - W * 0.19, 0, LaneX[Lane] + W * 0.19, LabelH),
          'TIE', clrBackground, 14)
      else
        // just WIN in either lane: YOU WIN spilled past the bulb housing
        LabelText(RectF(LaneX[Lane] - W * 0.19, 0, LaneX[Lane] + W * 0.19, LabelH),
          'WIN', clrBackground, 14);
    end
    else if Lane = FUserLane then
      LabelText(RectF(LaneX[Lane] - W * 0.19, 0, LaneX[Lane] + W * 0.19, LabelH),
        'YOU', clrYou, 15)
    else
      LabelText(RectF(LaneX[Lane] - W * 0.19, 0, LaneX[Lane] + W * 0.19, LabelH),
        'OTHER LANE', clrSubtle, 11);

    Canvas.Fill.Kind := TBrushKind.Solid;
    Canvas.Fill.Color := clrHousing;
    Canvas.FillRect(RectF(LaneX[Lane] - R * 1.6, LabelH + 2, LaneX[Lane] + R * 1.6,
      TreeH - 2), R * 0.6, R * 0.6, AllCorners, 1);
    if Lane = FUserLane then
    begin
      Canvas.Stroke.Kind := TBrushKind.Solid;
      Canvas.Stroke.Color := clrYou;
      Canvas.Stroke.Thickness := 2;
      Canvas.DrawRect(RectF(LaneX[Lane] - R * 1.6, LabelH + 2,
        LaneX[Lane] + R * 1.6, TreeH - 2), R * 0.6, R * 0.6, AllCorners, 1);
    end;

    // pre-stage and stage are pairs of small bulbs
    Bulb(LaneX[Lane] - SmallR * 1.3, RowY(0), SmallR, clrStage, PreStageLit(Lane));
    Bulb(LaneX[Lane] + SmallR * 1.3, RowY(0), SmallR, clrStage, PreStageLit(Lane));
    Bulb(LaneX[Lane] - SmallR * 1.3, RowY(1), SmallR, clrStage, StageLit(Lane));
    Bulb(LaneX[Lane] + SmallR * 1.3, RowY(1), SmallR, clrStage, StageLit(Lane));

    for I := 0 to 2 do
      Bulb(LaneX[Lane], RowY(2 + I), R, clrAmber, AmberLit(Lane, I, T));

    Bulb(LaneX[Lane], RowY(5), R, clrGreen, GreenLit(Lane, T));
    Bulb(LaneX[Lane], RowY(6), R, clrRed, (Lane = FUserLane) and FRedLit);
  end;

  // ----- staging view, then the whole track once you have gone -----
  TrackTop := TreeH + 8;
  TrackBottom := H;
  Scale := (TrackBottom - TrackTop) / (ViewFwdIn - ViewBackIn);
  if FUserLaunched then
  begin
    DrawTrack;
    Exit;
  end;

  State := Canvas.SaveState;
  try
    Canvas.IntersectClipRect(RectF(0, TrackTop, W, TrackBottom));
    for Lane := 0 to 1 do
    begin
      Canvas.Fill.Kind := TBrushKind.Solid;
      Canvas.Fill.Color := clrTrack;
      Canvas.FillRect(RectF(LaneX[Lane] - LaneW * 0.5, TrackTop,
        LaneX[Lane] + LaneW * 0.5, TrackBottom), 0, 0, AllCorners, 1);
      // "too far" zone past the stage beam
      Canvas.Fill.Color := clrRed;
      Canvas.FillRect(RectF(LaneX[Lane] - LaneW * 0.5, InchY(ViewFwdIn),
        LaneX[Lane] + LaneW * 0.5, InchY(TooFarIn)), 0, 0, AllCorners, 0.18);

      Beam(LaneX[Lane], 0, PreStageLit(Lane), 'PRE', Lane = 0, False);
      Beam(LaneX[Lane], StageBeamIn, StageLit(Lane), 'STAGE', Lane = 0, True);

      if Lane = FUserLane then
        DrawCar(LaneX[Lane], FCars[Lane].Pos, clrYou)
      else
        DrawCar(LaneX[Lane], FCars[Lane].Pos, clrOpponent);
    end;
  finally
    Canvas.RestoreState(State);
  end;
end;

end.
