#property copyright "Copyright 2026, Your Name Here"
#property link        "https://www.mql5.com"
#property version     "1.01"
#property description "TEMA/DEMA crossover system with alerts. MQL4 port."
#property strict
#property indicator_chart_window
#property indicator_buffers 4
#property indicator_color1  clrDodgerBlue
#property indicator_color2  clrOrangeRed
#property indicator_color3  clrLime
#property indicator_color4  clrRed
#property indicator_width1  1
#property indicator_width2  1
#property indicator_width3  1
#property indicator_width4  1

#define LINE_DEMA 0
#define LINE_TEMA 1

input int    InpFastType       = LINE_TEMA;
input int    InpFastPeriod     = 8;
input int    InpSlowType       = LINE_DEMA;
input int    InpSlowPeriod     = 21;
input int    InpAppliedPrice   = PRICE_CLOSE;
input bool   InpConfirmOnClose = true;
input bool   InpAlertPopup     = true;
input bool   InpAlertSound     = false;
input string InpSoundFile      = "alert.wav";
input bool   InpAlertPush      = false;
input bool   InpAlertEmail     = false;
input bool   InpShowLabel      = true;

double g_fast[], g_slow[], g_buy[], g_sell[];
double g_f1[], g_f2[], g_f3[];
double g_s1[], g_s2[], g_s3[];

double   g_alphaFast = 0.0;
double   g_alphaSlow = 0.0;
int      g_warmFast  = 0;
int      g_warmSlow  = 0;
int      g_firstSignal = 0;
string   g_labelText = "";
datetime g_lastAlert = 0;

string KindName(const int kind)
  {
   return(kind == LINE_TEMA ? "TEMA" : "DEMA");
  }

double AppliedPrice(const int i,
                    const double &open[],
                    const double &high[],
                    const double &low[],
                    const double &close[])
  {
   switch(InpAppliedPrice)
     {
      case PRICE_OPEN:     return(open[i]);
      case PRICE_HIGH:     return(high[i]);
      case PRICE_LOW:      return(low[i]);
      case PRICE_MEDIAN:   return((high[i] + low[i]) / 2.0);
      case PRICE_TYPICAL:  return((high[i] + low[i] + close[i]) / 3.0);
      case PRICE_WEIGHTED: return((high[i] + low[i] + 2.0 * close[i]) / 4.0);
      default:             return(close[i]);
     }
  }

double AdvanceLine(const int i,
                   const double price,
                   const double alpha,
                   const int kind,
                   double &e1[],
                   double &e2[],
                   double &e3[])
  {
   if(i == 0)
     {
      e1[0] = price;
      e2[0] = price;
      e3[0] = price;
     }
   else
     {
      e1[i] = e1[i - 1] + alpha * (price - e1[i - 1]);
      e2[i] = e2[i - 1] + alpha * (e1[i] - e2[i - 1]);
      e3[i] = e3[i - 1] + alpha * (e2[i] - e3[i - 1]);
     }
   if(kind == LINE_TEMA)
      return(3.0 * e1[i] - 3.0 * e2[i] + e3[i]);
   return(2.0 * e1[i] - e2[i]);
  }

void SendAlerts(const bool isBuy)
  {
   string tf = StringSubstr(EnumToString((ENUM_TIMEFRAMES)Period()), 7);
   string text = StringFormat("%s %s: %s(%d)/%s(%d) %s crossover",
                              _Symbol, tf,
                              KindName(InpFastType), InpFastPeriod,
                              KindName(InpSlowType), InpSlowPeriod,
                              isBuy ? "BUY (fast above slow)" : "SELL (fast below slow)");
   if(InpAlertPopup)
      Alert(text);
   if(InpAlertSound && StringLen(InpSoundFile) > 0)
      PlaySound(InpSoundFile);
   if(InpAlertPush)
      SendNotification(text);
   if(InpAlertEmail)
      SendMail("TEMA/DEMA Crossover", text);
  }

void UpdateLabel(const int bar)
  {
   if(!InpShowLabel)
     {
      Comment("");
      return;
     }
   string trend = "FLAT";
   if(g_fast[bar] > g_slow[bar])
      trend = "UP";
   else
      if(g_fast[bar] < g_slow[bar])
         trend = "DOWN";
   string text = StringFormat("%s(%d) / %s(%d)   Trend: %s",
                              KindName(InpFastType), InpFastPeriod,
                              KindName(InpSlowType), InpSlowPeriod, trend);
   if(text == g_labelText)
      return;
   g_labelText = text;
   Comment(text);
   ChartRedraw();
  }

int OnInit()
  {
   if(InpFastPeriod < 2 || InpSlowPeriod < 2)
     {
      Print("TEMA/DEMA Crossover: both periods must be >= 2.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpFastType == InpSlowType && InpFastPeriod == InpSlowPeriod)
     {
      Print("TEMA/DEMA Crossover: the two lines would be identical; change a type or a period.");
      return(INIT_PARAMETERS_INCORRECT);
     }

   g_alphaFast   = 2.0 / (InpFastPeriod + 1.0);
   g_alphaSlow   = 2.0 / (InpSlowPeriod + 1.0);
   g_warmFast    = 3 * InpFastPeriod;
   g_warmSlow    = 3 * InpSlowPeriod;
   g_firstSignal = (g_warmFast > g_warmSlow ? g_warmFast : g_warmSlow) + 1;

   SetIndexBuffer(0, g_fast);
   SetIndexStyle(0, DRAW_LINE);
   SetIndexEmptyValue(0, 0.0);
   SetIndexLabel(0, "Fast MA");
   ArraySetAsSeries(g_fast, false);

   SetIndexBuffer(1, g_slow);
   SetIndexStyle(1, DRAW_LINE);
   SetIndexEmptyValue(1, 0.0);
   SetIndexLabel(1, "Slow MA");
   ArraySetAsSeries(g_slow, false);

   SetIndexBuffer(2, g_buy);
   SetIndexStyle(2, DRAW_ARROW);
   SetIndexArrow(2, 233);
   SetIndexEmptyValue(2, 0.0);
   SetIndexLabel(2, "Cross Buy");
   ArraySetAsSeries(g_buy, false);

   SetIndexBuffer(3, g_sell);
   SetIndexStyle(3, DRAW_ARROW);
   SetIndexArrow(3, 234);
   SetIndexEmptyValue(3, 0.0);
   SetIndexLabel(3, "Cross Sell");
   ArraySetAsSeries(g_sell, false);

   IndicatorShortName(StringFormat("TEMA/DEMA Crossover(%s %d, %s %d)",
                                   KindName(InpFastType), InpFastPeriod,
                                   KindName(InpSlowType), InpSlowPeriod));
   IndicatorDigits(Digits);
   g_labelText = "";
   g_lastAlert = 0;
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   Comment("");
   ChartRedraw();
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

   if(rates_total <= g_firstSignal)
      return(0);

   if(prev_calculated == 0 || ArraySize(g_f1) < rates_total)
     {
      ArrayResize(g_f1, rates_total);
      ArrayResize(g_f2, rates_total);
      ArrayResize(g_f3, rates_total);
      ArrayResize(g_s1, rates_total);
      ArrayResize(g_s2, rates_total);
      ArrayResize(g_s3, rates_total);
      if(prev_calculated == 0)
        {
         ArrayInitialize(g_fast, 0.0);
         ArrayInitialize(g_slow, 0.0);
         ArrayInitialize(g_buy, 0.0);
         ArrayInitialize(g_sell, 0.0);
         g_lastAlert = 0;
        }
     }

   int start = (prev_calculated == 0) ? 0 : prev_calculated - 1;
   int alertBar = InpConfirmOnClose ? rates_total - 2 : rates_total - 1;

   for(int i = start; i < rates_total; i++)
     {
      double price = AppliedPrice(i, open, high, low, close);
      double fast  = AdvanceLine(i, price, g_alphaFast, InpFastType, g_f1, g_f2, g_f3);
      double slow  = AdvanceLine(i, price, g_alphaSlow, InpSlowType, g_s1, g_s2, g_s3);
      g_fast[i] = (i >= g_warmFast) ? fast : 0.0;
      g_slow[i] = (i >= g_warmSlow) ? slow : 0.0;
      g_buy[i]  = 0.0;
      g_sell[i] = 0.0;

      if(i < g_firstSignal)
         continue;
      if(InpConfirmOnClose && i == rates_total - 1)
         continue;

      bool crossUp   = (g_fast[i] > g_slow[i] && g_fast[i - 1] <= g_slow[i - 1]);
      bool crossDown = (g_fast[i] < g_slow[i] && g_fast[i - 1] >= g_slow[i - 1]);
      if(crossUp)
         g_buy[i] = low[i];
      if(crossDown)
         g_sell[i] = high[i];

      if(prev_calculated > 0 && i == alertBar && time[i] != g_lastAlert && (crossUp || crossDown))
        {
         g_lastAlert = time[i];
         SendAlerts(crossUp);
        }
     }

   UpdateLabel(alertBar);
   return(rates_total);
  }
