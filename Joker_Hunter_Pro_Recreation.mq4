#property copyright "Recreation from video - approximate"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 2

input int    LeftBars       = 12;
input int    RightBars      = 3;
input color  SellArrowColor = clrRed;
input color  BuyArrowColor  = clrLime;
input int    ArrowSize      = 2;
input int    ArrowOffset    = 15;
input bool   ShowTimer      = true;
input color  TimerColor     = clrWhite;
input int    TimerFontSize  = 10;

double SellBuffer[];
double BuyBuffer[];

string TimerObjName = "Joker_Recreation_Candle_Timer";

int OnInit()
  {
   IndicatorBuffers(2);

   SetIndexBuffer(0, SellBuffer);
   SetIndexStyle(0, DRAW_ARROW, STYLE_SOLID, ArrowSize, SellArrowColor);
   SetIndexArrow(0, 234);
   SetIndexEmptyValue(0, 0.0);

   SetIndexBuffer(1, BuyBuffer);
   SetIndexStyle(1, DRAW_ARROW, STYLE_SOLID, ArrowSize, BuyArrowColor);
   SetIndexArrow(1, 233);
   SetIndexEmptyValue(1, 0.0);

   EventSetTimer(1);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectDelete(0, TimerObjName);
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
   if(rates_total <= LeftBars + RightBars + 1)
      return(0);

   int limit = rates_total - prev_calculated;
   if(prev_calculated > 0)
      limit += RightBars + 1;
   else
      limit = rates_total - LeftBars - 1;

   for(int i = limit; i >= 0; i--)
     {
      if(i + LeftBars >= rates_total) continue;

      bool isSwingHigh = true;
      bool isSwingLow  = true;

      for(int l = 1; l <= LeftBars; l++)
        {
         if(high[i + l] >= high[i]) isSwingHigh = false;
         if(low[i + l]  <= low[i])  isSwingLow  = false;
        }

      for(int r = 1; r <= RightBars && r <= i; r++)
        {
         if(high[i - r] > high[i]) isSwingHigh = false;
         if(low[i - r]  < low[i])  isSwingLow  = false;
        }

      if(isSwingHigh)
         SellBuffer[i] = high[i] + (ArrowOffset * Point);
      else
         SellBuffer[i] = 0.0;

      if(isSwingLow)
         BuyBuffer[i] = low[i] - (ArrowOffset * Point);
      else
         BuyBuffer[i] = 0.0;
     }

   UpdateCandleTimer();
   return(rates_total);
  }

void OnTimer()
  {
   UpdateCandleTimer();
  }

void UpdateCandleTimer()
  {
   if(!ShowTimer) return;

   int secondsLeft = (int)(Time[0] + PeriodSeconds() - TimeCurrent());
   if(secondsLeft < 0) secondsLeft = 0;

   int mins = secondsLeft / 60;
   int secs = secondsLeft % 60;

   string text = StringFormat("<--%02d:%02d", mins, secs);

   if(ObjectFind(0, TimerObjName) < 0)
     {
      ObjectCreate(0, TimerObjName, OBJ_TEXT, 0, Time[0] + PeriodSeconds() * 2, Close[0]);
      ObjectSetString(0, TimerObjName, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, TimerObjName, OBJPROP_FONTSIZE, TimerFontSize);
      ObjectSetInteger(0, TimerObjName, OBJPROP_COLOR, TimerColor);
      ObjectSetInteger(0, TimerObjName, OBJPROP_ANCHOR, ANCHOR_LEFT);
      ObjectSetInteger(0, TimerObjName, OBJPROP_SELECTABLE, false);
     }

   ObjectMove(0, TimerObjName, 0, Time[0] + PeriodSeconds() * 2, Close[0]);
   ObjectSetString(0, TimerObjName, OBJPROP_TEXT, text);
  }
