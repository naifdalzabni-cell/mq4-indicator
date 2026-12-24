#property copyright "Rustam Agayev"
#property version   "1.00"
#property description "Marks liquidity levels (swing highs/lows, equal highs/lows, previous day and Asian range) and signals a sweep when a candle wicks through a level and closes back inside it."
#property description "Signals are confirmed on closed bars only and do not repaint."
#property strict
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_color1  clrDodgerBlue
#property indicator_color2  clrOrangeRed
#property indicator_width1  2
#property indicator_width2  2

input int    InpSwingLeft   = 5;     // Swing: bars on the left
input int    InpSwingRight  = 5;     // Swing: bars on the right (confirmation delay)
input bool   InpUseEqual    = true;  // Mark equal highs / lows
input int    InpEqualTol    = 30;    // Equal highs / lows tolerance (points)
input bool   InpUsePrevDay  = true;  // Previous day high / low
input bool   InpUseAsia     = true;  // Asian session high / low
input int    InpAsiaStart   = 0;     // Asian session start (server time, hour)
input int    InpAsiaEnd     = 8;     // Asian session end (server time, hour)
input int    InpMaxAge      = 300;   // A level expires after this many bars
input int    InpMinPen      = 10;    // Minimum wick beyond the level (points)
input double InpMinWick     = 0.0;   // Minimum wick share of the candle range (0-1, 0 = off)
input int    InpHistoryBars = 2000;  // Bars of history to process
input bool   InpShowLevels  = true;  // Draw liquidity levels
input bool   InpShowLabels  = true;  // Label each sweep
input color  InpHighColor   = clrTomato;      // Buy-side liquidity (highs)
input color  InpLowColor    = clrDeepSkyBlue; // Sell-side liquidity (lows)
input color  InpUsedColor   = clrDarkGray;    // Broken or expired levels
input bool   InpAlert       = true;  // Pop-up alert on a new sweep
input bool   InpPush        = false; // Push notification to MT4 mobile

struct SLevel
  {
   double            price;
   bool              isHigh;
   int               kind;
   int               bar;
   string            name;
  };

enum ENUM_LEVEL_KIND
  {
   KIND_SWING    = 0,
   KIND_EQUAL    = 1,
   KIND_PREV_DAY = 2,
   KIND_ASIA     = 3
  };

double BufBull[];
double BufBear[];

SLevel   g_levels[];
string   g_prefix   = "LSW_";
int      g_counter  = 0;
int      g_lastDone = -1;
bool     g_intraday = true;
long     g_curDay   = -1;
int      g_daysSeen = 0;
double   g_dayHigh  = 0.0;
double   g_dayLow   = 0.0;
bool     g_asiaOn   = false;
bool     g_asiaFull = false;
double   g_asiaHigh = 0.0;
double   g_asiaLow  = 0.0;
datetime g_asiaFrom = 0;
datetime g_lastAlertBull = 0;
datetime g_lastAlertBear = 0;

void PurgeObjects()
  {
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
     {
      string nm = ObjectName(i);
      if(StringFind(nm, g_prefix) == 0)
         ObjectDelete(nm);
     }
  }

string KindName(const int kind, const bool isHigh)
  {
   switch(kind)
     {
      case KIND_EQUAL:
         return(isHigh ? "EQH" : "EQL");
      case KIND_PREV_DAY:
         return(isHigh ? "PDH" : "PDL");
      case KIND_ASIA:
         return(isHigh ? "Asia H" : "Asia L");
     }
   return(isHigh ? "Swing H" : "Swing L");
  }

string JoinKind(const string text, const SLevel &level)
  {
   string k = KindName(level.kind, level.isHigh);
   if(text == "")
      return(k);
   if(StringFind(text, k) >= 0)
      return(text);
   return(text + "+" + k);
  }

void StyleLevel(const string name, const bool isHigh, const int kind)
  {
   if(name == "")
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, isHigh ? InpHighColor : InpLowColor);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, (kind == KIND_EQUAL || kind == KIND_PREV_DAY) ? 2 : 1);
   int style = STYLE_SOLID;
   if(kind == KIND_PREV_DAY)
      style = STYLE_DASH;
   if(kind == KIND_ASIA)
      style = STYLE_DOT;
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
  }

void AddLevel(const double price, const bool isHigh, const int kind, const datetime from, const int bar)
  {
   if(price <= 0.0)
      return;

   int n = ArraySize(g_levels);
   ArrayResize(g_levels, n + 1);
   g_levels[n].price  = price;
   g_levels[n].isHigh = isHigh;
   g_levels[n].kind   = kind;
   g_levels[n].bar    = bar;
   g_levels[n].name   = "";

   if(!InpShowLevels)
      return;

   string name = g_prefix + "L" + IntegerToString(g_counter++);
   if(!ObjectCreate(0, name, OBJ_TREND, 0, from, price, from + PeriodSeconds(), price))
      return;
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP,
                   KindName(kind, isHigh) + " " + DoubleToString(price, _Digits));
   StyleLevel(name, isHigh, kind);
   g_levels[n].name = name;
  }

void CloseLevel(const int i, const datetime at, const bool swept)
  {
   string name = g_levels[i].name;
   if(name != "")
     {
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, name, OBJPROP_TIME, 1, at);
      if(!swept)
        {
         ObjectSetInteger(0, name, OBJPROP_COLOR, InpUsedColor);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
        }
     }
   int last = ArraySize(g_levels) - 1;
   g_levels[i] = g_levels[last];
   ArrayResize(g_levels, last);
  }

void MarkSweep(const datetime at, const double price, const string text, const bool bull)
  {
   if(!InpShowLabels)
      return;
   string name = g_prefix + "T" + IntegerToString(g_counter++);
   if(!ObjectCreate(0, name, OBJ_TEXT, 0, at, price))
      return;
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, bull ? InpLowColor : InpHighColor);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

bool IsSwing(const int s, const double &price[], const bool isHigh)
  {
   for(int k = 1; k <= InpSwingLeft; k++)
      if(isHigh ? price[s - k] >= price[s] : price[s - k] <= price[s])
         return(false);
   for(int k = 1; k <= InpSwingRight; k++)
      if(isHigh ? price[s + k] > price[s] : price[s + k] < price[s])
         return(false);
   return(true);
  }

int EqualKind(const double price, const bool isHigh)
  {
   if(!InpUseEqual)
      return(KIND_SWING);

   double tol   = InpEqualTol * _Point;
   bool   found = false;
   for(int i = 0; i < ArraySize(g_levels); i++)
     {
      if(g_levels[i].isHigh != isHigh)
         continue;
      if(g_levels[i].kind != KIND_SWING && g_levels[i].kind != KIND_EQUAL)
         continue;
      if(MathAbs(g_levels[i].price - price) > tol)
         continue;
      found = true;
      if(g_levels[i].kind == KIND_SWING)
        {
         g_levels[i].kind = KIND_EQUAL;
         StyleLevel(g_levels[i].name, isHigh, KIND_EQUAL);
        }
     }
   return(found ? KIND_EQUAL : KIND_SWING);
  }

void Notify(const string what, const datetime at, const bool bull)
  {
   if(bull ? at <= g_lastAlertBull : at <= g_lastAlertBear)
      return;
   if(bull)
      g_lastAlertBull = at;
   else
      g_lastAlertBear = at;
   string tf = StringSubstr(EnumToString((ENUM_TIMEFRAMES)Period()), 7);
   string text = StringFormat("Liquidity Sweep %s %s: %s", _Symbol, tf, what);
   if(InpAlert)
      Alert(text);
   if(InpPush)
      SendNotification(text);
  }

void ResetState()
  {
   PurgeObjects();
   ArrayResize(g_levels, 0);
   g_counter  = 0;
   g_curDay   = -1;
   g_daysSeen = 0;
   g_asiaOn   = false;
   g_asiaFull = false;
  }

void ProcessBar(const int b, const datetime &time[], const double &open[],
                const double &high[], const double &low[], const double &close[],
                const bool live)
  {
   BufBull[b] = 0.0;
   BufBear[b] = 0.0;

   MqlDateTime dt;
   TimeToStruct(time[b], dt);

   long day = (long)time[b] / 86400;
   if(day != g_curDay)
     {
      if(g_curDay >= 0)
         g_daysSeen++;
      if(InpUsePrevDay && g_intraday && g_daysSeen >= 2)
        {
         AddLevel(g_dayHigh, true, KIND_PREV_DAY, time[b], b - 1);
         AddLevel(g_dayLow, false, KIND_PREV_DAY, time[b], b - 1);
        }
      g_curDay  = day;
      g_dayHigh = high[b];
      g_dayLow  = low[b];
     }

   bool inAsia = (dt.hour >= InpAsiaStart && dt.hour < InpAsiaEnd);
   if(InpUseAsia && g_intraday && g_asiaOn && !inAsia)
     {
      if(g_asiaFull)
        {
         AddLevel(g_asiaHigh, true, KIND_ASIA, g_asiaFrom, b - 1);
         AddLevel(g_asiaLow, false, KIND_ASIA, g_asiaFrom, b - 1);
        }
      g_asiaOn = false;
     }

   string bullText = "";
   string bearText = "";
   double pen      = InpMinPen * _Point;
   double range    = high[b] - low[b];
   double upWick   = high[b] - MathMax(open[b], close[b]);
   double downWick = MathMin(open[b], close[b]) - low[b];

   for(int i = ArraySize(g_levels) - 1; i >= 0; i--)
     {
      if(g_levels[i].bar >= b)
         continue;
      if(b - g_levels[i].bar > InpMaxAge)
        {
         CloseLevel(i, time[b], false);
         continue;
        }
      double p = g_levels[i].price;
      if(g_levels[i].isHigh)
        {
         if(close[b] > p)
            CloseLevel(i, time[b], false);
         else
            if(high[b] > p && high[b] - p >= pen)
              {
               if(range > 0.0 && upWick >= InpMinWick * range)
                  bearText = JoinKind(bearText, g_levels[i]);
               CloseLevel(i, time[b], true);
              }
        }
      else
        {
         if(close[b] < p)
            CloseLevel(i, time[b], false);
         else
            if(low[b] < p && p - low[b] >= pen)
              {
               if(range > 0.0 && downWick >= InpMinWick * range)
                  bullText = JoinKind(bullText, g_levels[i]);
               CloseLevel(i, time[b], true);
              }
        }
     }

   if(bearText != "")
     {
      BufBear[b] = high[b];
      MarkSweep(time[b], high[b], bearText, false);
      if(live)
         Notify(StringFormat("bearish sweep of %s at %s", bearText, DoubleToString(high[b], _Digits)), time[b], false);
     }
   if(bullText != "")
     {
      BufBull[b] = low[b];
      MarkSweep(time[b], low[b], bullText, true);
      if(live)
         Notify(StringFormat("bullish sweep of %s at %s", bullText, DoubleToString(low[b], _Digits)), time[b], true);
     }

   int s = b - InpSwingRight;
   if(s - InpSwingLeft >= 0)
     {
      if(IsSwing(s, high, true))
         AddLevel(high[s], true, EqualKind(high[s], true), time[s], b);
      if(IsSwing(s, low, false))
         AddLevel(low[s], false, EqualKind(low[s], false), time[s], b);
     }

   g_dayHigh = MathMax(g_dayHigh, high[b]);
   g_dayLow  = MathMin(g_dayLow, low[b]);
   if(inAsia)
     {
      if(!g_asiaOn)
        {
         g_asiaOn   = true;
         g_asiaFull = (dt.hour == InpAsiaStart);
         g_asiaHigh = high[b];
         g_asiaLow  = low[b];
         g_asiaFrom = time[b];
        }
      else
        {
         g_asiaHigh = MathMax(g_asiaHigh, high[b]);
         g_asiaLow  = MathMin(g_asiaLow, low[b]);
        }
     }
  }

int OnInit()
  {
   if(InpSwingLeft < 1 || InpSwingRight < 1)
     {
      Print("Swing bars on each side must be at least 1.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpAsiaStart < 0 || InpAsiaStart > 23 || InpAsiaEnd < 1 || InpAsiaEnd > 24 || InpAsiaStart >= InpAsiaEnd)
     {
      Print("Asian session hours must be 0-24, with the start before the end.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpMinWick < 0.0 || InpMinWick >= 1.0)
     {
      Print("Minimum wick share must be between 0 and 1.");
      return(INIT_PARAMETERS_INCORRECT);
     }

   SetIndexBuffer(0, BufBull);
   SetIndexStyle(0, DRAW_ARROW);
   SetIndexArrow(0, 233);
   SetIndexEmptyValue(0, 0.0);
   SetIndexLabel(0, "Bullish sweep");
   ArraySetAsSeries(BufBull, false);

   SetIndexBuffer(1, BufBear);
   SetIndexStyle(1, DRAW_ARROW);
   SetIndexArrow(1, 234);
   SetIndexEmptyValue(1, 0.0);
   SetIndexLabel(1, "Bearish sweep");
   ArraySetAsSeries(BufBear, false);

   g_intraday = (Period() < PERIOD_D1);
   IndicatorShortName("Liquidity Sweep");
   IndicatorDigits(Digits);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   PurgeObjects();
  }

int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
  {
   ArraySetAsSeries(time, false);
   ArraySetAsSeries(open, false);
   ArraySetAsSeries(high, false);
   ArraySetAsSeries(low, false);
   ArraySetAsSeries(close, false);
   ArraySetAsSeries(tick_volume, false);
   ArraySetAsSeries(volume, false);
   ArraySetAsSeries(spread, false);

   int minBars = InpSwingLeft + InpSwingRight + 3;
   if(rates_total < minBars)
      return(0);

   int lastClosed = rates_total - 2;
   if(prev_calculated == 0 || g_lastDone < 0 || g_lastDone > lastClosed)
     {
      ResetState();
      ArrayInitialize(BufBull, 0.0);
      ArrayInitialize(BufBear, 0.0);
      int start = (InpSwingLeft + InpSwingRight + 1 > rates_total - 1 - InpHistoryBars)
                  ? InpSwingLeft + InpSwingRight + 1
                  : rates_total - 1 - InpHistoryBars;
      g_lastDone = start - 1;
     }

   BufBull[rates_total - 1] = 0.0;
   BufBear[rates_total - 1] = 0.0;

   for(int b = g_lastDone + 1; b <= lastClosed; b++)
      ProcessBar(b, time, open, high, low, close, prev_calculated > 0 && b == lastClosed);
   g_lastDone = lastClosed;

   ChartRedraw();
   return(rates_total);
  }
