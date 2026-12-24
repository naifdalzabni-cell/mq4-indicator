#property copyright "Cristian Ciunae"
#property link      "https://www.mql5.com/en/users/ciunae"
#property version   "1.25"
#property description "ICT structure visualizer: liquidity sweep -> market structure shift -> FVG. Analysis only. MQL4 port."
#property strict
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_color1  clrDodgerBlue
#property indicator_color2  clrOrangeRed
#property indicator_width1  2
#property indicator_width2  2

input bool   InpUsePDHL      = true;
input bool   InpUseAsia      = true;
input int    InpAsiaStart    = 1;
input int    InpAsiaEnd      = 8;
input int    InpSwingLen     = 3;
input int    InpMaxBarsToMSS = 24;
input double InpDisplaceATR  = 1.0;
input int    InpATRPeriod    = 14;
input bool   InpShowPools    = true;
input int    InpPoolDays     = 3;
input bool   InpSweepLabels  = false;
input bool   InpShowFVG      = true;
input int    InpFVGOpacity   = 25;
input bool   InpShowLabels   = true;
input bool   InpShowPanel    = true;
input bool   InpAlerts       = false;
input bool   InpPush         = false;
input bool   InpEmail        = false;
input color  InpPoolColor    = clrGray;
input color  InpBuyColor     = clrDodgerBlue;
input color  InpSellColor    = clrOrangeRed;
input int    InpHistoryBars  = 3000;

double BufBuy[], BufSell[];
string PFX = "ICTV_";

struct Setup
  {
   bool     active;
   int      dir;
   double   extreme;
   double   structLevel;
   datetime sweepTime;
   int      sweepBar;
   string   poolName;
  };
Setup S[2];
string gStatus = "waiting for a sweep";
bool   gLive   = false;

void PurgeObjects()
  {
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
     {
      string nm = ObjectName(i);
      if(StringFind(nm, PFX) == 0)
         ObjectDelete(nm);
     }
  }

color Tint(color c, int pct)
  {
   int ci = (int)c;
   int bi = (int)ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   pct = MathMax(0, MathMin(100, pct));
   int r = ((ci & 0xFF)         * pct + (bi & 0xFF)         * (100 - pct)) / 100;
   int g = (((ci >> 8) & 0xFF)  * pct + ((bi >> 8) & 0xFF)  * (100 - pct)) / 100;
   int b = (((ci >> 16) & 0xFF) * pct + ((bi >> 16) & 0xFF) * (100 - pct)) / 100;
   return (color)(r | (g << 8) | (b << 16));
  }

void GetDailyPools(datetime t, double &pdh, double &pdl)
  {
   pdh = 0;
   pdl = 0;
   if(!InpUsePDHL)
      return;
   int sh = iBarShift(_Symbol, PERIOD_D1, t, false);
   if(sh < 0)
      return;
   pdh = iHigh(_Symbol, PERIOD_D1, sh + 1);
   pdl = iLow(_Symbol, PERIOD_D1, sh + 1);
  }

void GetAsiaPools(const int i, const datetime &time[], const double &high[], const double &low[],
                  double &ah, double &al)
  {
   ah = 0;
   al = 0;
   if(!InpUseAsia)
      return;
   MqlDateTime dt;
   TimeToStruct(time[i], dt);
   if(dt.hour < InpAsiaEnd)
      return;
   datetime day0  = time[i] - (datetime)(dt.hour * 3600 + dt.min * 60 + dt.sec);
   datetime tFrom = day0 + (datetime)(InpAsiaStart * 3600);
   datetime tTo   = day0 + (datetime)(InpAsiaEnd * 3600);

   int maxLook = 400;
   if(Period() <= 1 && maxLook < 600)
      maxLook = 600;
   for(int k = i; k > i - maxLook && k > 0; k--)
     {
      if(time[k] < tFrom)
         break;
      if(time[k] >= tTo)
         continue;
      if(ah == 0)
        {
         ah = high[k];
         al = low[k];
        }
      else
        {
         ah = MathMax(ah, high[k]);
         al = MathMin(al, low[k]);
        }
     }
  }

void DrawPoolTick(const int i, const datetime &time[], double price, const string label)
  {
   datetime day0 = time[i] - (time[i] % 86400);
   string nm = PFX + "pool_" + label + "_" + IntegerToString((long)day0);
   if(ObjectFind(0, nm) >= 0)
      return;
   ObjectCreate(0, nm, OBJ_TREND, 0, time[i], price, day0 + 86400, price);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, InpPoolColor);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, label + " liquidity pool " + DoubleToString(price, _Digits));
   if(InpShowLabels)
     {
      string tl = nm + "_lbl";
      ObjectCreate(0, tl, OBJ_TEXT, 0, time[i], price);
      ObjectSetString(0, tl, OBJPROP_TEXT, label);
      ObjectSetInteger(0, tl, OBJPROP_COLOR, InpPoolColor);
      ObjectSetInteger(0, tl, OBJPROP_FONTSIZE, 7);
      ObjectSetInteger(0, tl, OBJPROP_SELECTABLE, false);
     }
  }

double LastSwing(const int i, const double &high[], const double &low[], int dir)
  {
   int n = InpSwingLen;
   int lookback = 80;
   if(Period() <= 1 && lookback < 200)
      lookback = 200;
   for(int k = i - n - 1; k > i - lookback && k > n; k--)
     {
      bool ok = true;
      for(int j = 1; j <= n && ok; j++)
        {
         if(dir < 0)
           {
            if(low[k - j] <= low[k] || low[k + j] < low[k])
               ok = false;
           }
         else
           {
            if(high[k - j] >= high[k] || high[k + j] > high[k])
               ok = false;
           }
        }
      if(ok)
         return (dir < 0) ? low[k] : high[k];
     }
   return 0;
  }

void CheckSweep(const int i, const datetime &time[], const double &high[], const double &low[],
                const double &close[], double pool, string name, int dir)
  {
   if(pool <= 0)
      return;
   int d = (dir < 0) ? 0 : 1;
   if(S[d].active)
      return;

   bool swept = (dir < 0) ? (high[i] > pool && close[i] < pool)
                          : (low[i] < pool && close[i] > pool);
   if(!swept)
      return;

   double lvl = LastSwing(i, high, low, dir);
   if(lvl <= 0)
      return;

   S[d].active      = true;
   S[d].dir         = dir;
   S[d].extreme     = (dir < 0) ? high[i] : low[i];
   S[d].structLevel = lvl;
   S[d].sweepTime   = time[i];
   S[d].sweepBar    = i;
   S[d].poolName    = name;

   string nm = PFX + "sweep_" + IntegerToString(i);
   ObjectCreate(0, nm, OBJ_ARROW, 0, time[i], S[d].extreme);
   ObjectSetInteger(0, nm, OBJPROP_ARROWCODE, dir < 0 ? 242 : 241);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, dir < 0 ? InpSellColor : InpBuyColor);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP,
                   StringFormat("%s swept %s - watching for structure shift",
                                name, DoubleToString(pool, _Digits)));
   if(InpShowLabels && InpSweepLabels)
     {
      string sl = nm + "_lbl";
      ObjectCreate(0, sl, OBJ_TEXT, 0, time[i], S[d].extreme);
      ObjectSetString(0, sl, OBJPROP_TEXT, "Sweep " + name);
      ObjectSetInteger(0, sl, OBJPROP_COLOR, dir < 0 ? InpSellColor : InpBuyColor);
      ObjectSetInteger(0, sl, OBJPROP_FONTSIZE, 7);
      ObjectSetInteger(0, sl, OBJPROP_SELECTABLE, false);
     }
   gStatus = StringFormat("%s swept - WATCHING for %s structure shift",
                          name, dir < 0 ? "bearish" : "bullish");
  }

void ConfirmSetup(const int d, const int dir, const int i, const datetime &time[],
                  const double &high[], const double &low[], const double &close[])
  {
   string nm = PFX + "mss_" + IntegerToString(i);
   ObjectCreate(0, nm, OBJ_TREND, 0, S[d].sweepTime, S[d].structLevel, time[i], S[d].structLevel);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, dir < 0 ? InpSellColor : InpBuyColor);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, "MSS - structure broken with displacement");

   string lb = PFX + "msslbl_" + IntegerToString(i);
   ObjectCreate(0, lb, OBJ_TEXT, 0, time[i], S[d].structLevel);
   ObjectSetString(0, lb, OBJPROP_TEXT, "MSS");
   ObjectSetInteger(0, lb, OBJPROP_COLOR, dir < 0 ? InpSellColor : InpBuyColor);
   ObjectSetInteger(0, lb, OBJPROP_FONTSIZE, 8);

   double fvgHi = 0, fvgLo = 0;
   bool haveFVG = false;
   if(dir < 0 && high[i] < low[i - 2])
     {
      fvgHi = low[i - 2];
      fvgLo = high[i];
      haveFVG = true;
     }
   if(dir > 0 && low[i] > high[i - 2])
     {
      fvgHi = low[i];
      fvgLo = high[i - 2];
      haveFVG = true;
     }

   double entry = close[i];
   if(haveFVG)
     {
      entry = (fvgHi + fvgLo) / 2.0;
      if(InpShowFVG)
        {
         datetime t2 = time[i] + (datetime)(PeriodSeconds() * 12);
         string fn = PFX + "fvg_" + IntegerToString(i);
         ObjectCreate(0, fn, OBJ_RECTANGLE, 0, time[i - 2], fvgHi, t2, fvgLo);
         color base = (dir < 0) ? InpSellColor : InpBuyColor;
         ObjectSetInteger(0, fn, OBJPROP_COLOR, Tint(base, InpFVGOpacity));
         ObjectSetInteger(0, fn, OBJPROP_STYLE, STYLE_DOT);
         ObjectSetInteger(0, fn, OBJPROP_BACK, true);
         ObjectSetInteger(0, fn, OBJPROP_SELECTABLE, false);
         ObjectSetString(0, fn, OBJPROP_TOOLTIP, "FVG left by the displacement candle");
         if(InpShowLabels)
           {
            string fl = fn + "_lbl";
            ObjectCreate(0, fl, OBJ_TEXT, 0, time[i - 2], fvgHi);
            ObjectSetString(0, fl, OBJPROP_TEXT, "FVG");
            ObjectSetInteger(0, fl, OBJPROP_COLOR, base);
            ObjectSetInteger(0, fl, OBJPROP_FONTSIZE, 7);
            ObjectSetInteger(0, fl, OBJPROP_SELECTABLE, false);
           }
        }
     }

   if(dir < 0)
      BufSell[i] = high[i];
   else
      BufBuy[i] = low[i];

   string en = PFX + "entry_" + IntegerToString(i);
   ObjectCreate(0, en, OBJ_TEXT, 0, time[i], dir < 0 ? high[i] : low[i]);
   ObjectSetString(0, en, OBJPROP_TEXT, StringFormat(" CONFIRMED %s (%s)",
                    dir < 0 ? "SELL" : "BUY", S[d].poolName));
   ObjectSetInteger(0, en, OBJPROP_COLOR, dir < 0 ? InpSellColor : InpBuyColor);
   ObjectSetInteger(0, en, OBJPROP_FONTSIZE, 8);

   gStatus = StringFormat("%s setup CONFIRMED at %s (%s) - entry %s",
                          dir < 0 ? "SELL" : "BUY",
                          TimeToString(time[i]), S[d].poolName, DoubleToString(entry, _Digits));

   if(gLive)
     {
      string tf = StringSubstr(EnumToString((ENUM_TIMEFRAMES)Period()), 7);
      string msg = StringFormat("%s %s: %s setup confirmed (%s)", _Symbol, tf,
                                dir < 0 ? "SELL" : "BUY", S[d].poolName);
      if(StringLen(msg) > 250)
         msg = StringSubstr(msg, 0, 250);
      if(InpAlerts)
         Alert(msg);
      if(InpPush)
         SendNotification(msg);
      if(InpEmail)
         SendMail("ICT Structure Visualizer - " + _Symbol, msg);
     }
  }

void ProcessBar(const int i, const datetime &time[], const double &open[],
                const double &high[], const double &low[], const double &close[], double atr)
  {
   double pdh = 0, pdl = 0, ah = 0, al = 0;
   GetDailyPools(time[i], pdh, pdl);
   GetAsiaPools(i, time, high, low, ah, al);

   bool asiaOK = (Period() <= 60);
   bool recent = (InpPoolDays <= 0) ||
                 (time[i] >= iTime(_Symbol, 0, 0) - (datetime)(InpPoolDays * 86400));
   if(InpShowPools && recent)
     {
      if(InpUsePDHL && pdh > 0)
         DrawPoolTick(i, time, pdh, "PDH");
      if(InpUsePDHL && pdl > 0)
         DrawPoolTick(i, time, pdl, "PDL");
      if(InpUseAsia && asiaOK && ah > 0)
         DrawPoolTick(i, time, ah, "Asia H");
      if(InpUseAsia && asiaOK && al > 0)
         DrawPoolTick(i, time, al, "Asia L");
     }

   CheckSweep(i, time, high, low, close, pdh, "PDH", -1);
   if(asiaOK)
      CheckSweep(i, time, high, low, close, ah, "AsiaH", -1);
   CheckSweep(i, time, high, low, close, pdl, "PDL", +1);
   if(asiaOK)
      CheckSweep(i, time, high, low, close, al, "AsiaL", +1);

   for(int d = 0; d < 2; d++)
     {
      if(!S[d].active)
         continue;
      int dir = (d == 0) ? -1 : +1;

      if((dir < 0 && high[i] > S[d].extreme) || (dir > 0 && low[i] < S[d].extreme))
        {
         S[d].active = false;
         continue;
        }

      int maxBars = InpMaxBarsToMSS;
      if(Period() <= 1 && maxBars < 200)
         maxBars = 200;
      if(i - S[d].sweepBar > maxBars)
        {
         S[d].active = false;
         continue;
        }

      bool broken = (dir < 0) ? (close[i] < S[d].structLevel) : (close[i] > S[d].structLevel);
      if(!broken)
         continue;

      double range = high[i] - low[i];
      if(range < InpDisplaceATR * atr)
         continue;

      ConfirmSetup(d, dir, i, time, high, low, close);
      S[d].active = false;
     }
  }

void DrawPanel()
  {
   if(!InpShowPanel)
     {
      Comment("");
      return;
     }
   string tf = StringSubstr(EnumToString((ENUM_TIMEFRAMES)Period()), 7);
   string txt = StringFormat("ICT Structure Visualizer | %s %s\n%s", _Symbol, tf, gStatus);
   Comment(txt);
  }

int OnInit()
  {
   SetIndexBuffer(0, BufBuy);
   SetIndexStyle(0, DRAW_ARROW);
   SetIndexArrow(0, 233);
   SetIndexEmptyValue(0, 0.0);
   SetIndexLabel(0, "Buy setup");
   ArraySetAsSeries(BufBuy, false);

   SetIndexBuffer(1, BufSell);
   SetIndexStyle(1, DRAW_ARROW);
   SetIndexArrow(1, 234);
   SetIndexEmptyValue(1, 0.0);
   SetIndexLabel(1, "Sell setup");
   ArraySetAsSeries(BufSell, false);

   for(int d = 0; d < 2; d++)
      S[d].active = false;
   IndicatorShortName("ICT Structure Visualizer");
   IndicatorDigits(Digits);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   PurgeObjects();
   Comment("");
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

   int minBars = 300;
   int minStart = 210;
   if(Period() <= 1)
     {
      minBars = 60;
      minStart = 60;
     }
   if(rates_total < minBars)
      return 0;

   int start = prev_calculated - 1;
   if(prev_calculated == 0)
     {
      ArrayInitialize(BufBuy, 0.0);
      ArrayInitialize(BufSell, 0.0);
      PurgeObjects();
      for(int d = 0; d < 2; d++)
         S[d].active = false;
      start = (minStart > rates_total - InpHistoryBars) ? minStart : rates_total - InpHistoryBars;
     }
   if(start < minStart)
      start = minStart;

   gLive = (prev_calculated > 0);
   for(int i = start; i <= rates_total - 2; i++)
     {
      BufBuy[i] = 0.0;
      BufSell[i] = 0.0;
      double atr = iATR(_Symbol, 0, InpATRPeriod, rates_total - 1 - i);
      if(atr <= 0)
         continue;
      ProcessBar(i, time, open, high, low, close, atr);
     }
   BufBuy[rates_total - 1] = 0.0;
   BufSell[rates_total - 1] = 0.0;

   DrawPanel();
   return rates_total;
  }
