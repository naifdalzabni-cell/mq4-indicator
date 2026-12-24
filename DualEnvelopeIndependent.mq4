#property copyright "Amarnath Kondiyan Mohan"
#property version   "2.61"
#property strict
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_color1  clrDodgerBlue
#property indicator_color2  clrOrangeRed
#property indicator_width1  2
#property indicator_width2  2

input int    InpEnv1Period  = 14;
input int    InpEnv1Method  = MODE_SMA;
input int    InpEnv1Price   = PRICE_CLOSE;
input double InpEnv1Dev     = 0.1;
input int    InpEnv2Period  = 21;
input int    InpEnv2Method  = MODE_EMA;
input int    InpEnv2Price   = PRICE_CLOSE;
input double InpEnv2Dev     = 0.25;
input bool   InpAllowMultiple = false;
input color  InpTargetColor   = clrMediumSeaGreen;
input color  InpSLColor       = clrCrimson;
input int    InpBandLength    = 5;
input double InpBaseLot       = 0.1;
input double InpMartingale    = 2.0;

struct SimTrade
  {
   int    type;
   double entry;
   double tp;
   double sl;
   double lot;
  };

double BuyBuf[], SellBuf[];
SimTrade trades[];
int      active_count = 0;
double   current_lot = 0.1;
int      gP1 = 14, gP2 = 21;
int      gM1 = MODE_SMA, gM2 = MODE_EMA;
int      gPR1 = PRICE_CLOSE, gPR2 = PRICE_CLOSE;
string   gPrefix = "EnvBO_";

void PurgeObjects()
  {
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
     {
      string nm = ObjectName(i);
      if(StringFind(nm, gPrefix) == 0)
         ObjectDelete(nm);
     }
  }

int OnInit()
  {
   gP1 = (InpEnv1Period < 2) ? 14 : InpEnv1Period;
   gP2 = (InpEnv2Period < 2) ? 21 : InpEnv2Period;
   gM1 = (InpEnv1Method < 0 || InpEnv1Method > 3) ? MODE_SMA : InpEnv1Method;
   gM2 = (InpEnv2Method < 0 || InpEnv2Method > 3) ? MODE_EMA : InpEnv2Method;
   gPR1 = (InpEnv1Price < 0 || InpEnv1Price > 6) ? PRICE_CLOSE : InpEnv1Price;
   gPR2 = (InpEnv2Price < 0 || InpEnv2Price > 6) ? PRICE_CLOSE : InpEnv2Price;

   SetIndexBuffer(0, BuyBuf);
   SetIndexStyle(0, DRAW_ARROW);
   SetIndexArrow(0, 233);
   SetIndexEmptyValue(0, 0.0);
   SetIndexLabel(0, "Buy");
   ArraySetAsSeries(BuyBuf, false);

   SetIndexBuffer(1, SellBuf);
   SetIndexStyle(1, DRAW_ARROW);
   SetIndexArrow(1, 234);
   SetIndexEmptyValue(1, 0.0);
   SetIndexLabel(1, "Sell");
   ArraySetAsSeries(SellBuf, false);

   active_count = 0;
   current_lot = InpBaseLot;
   ArrayResize(trades, 500);
   IndicatorShortName("Dual Envelope Independent");
   IndicatorDigits(Digits);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   PurgeObjects();
  }

int OnCalculate(const int rates, const int prev, const datetime &time[],
                const double &open[], const double &high[], const double &low[],
                const double &close[], const long &tick[], const long &vol[],
                const int &spr[])
  {
   ArraySetAsSeries(time, false);
   ArraySetAsSeries(open, false);
   ArraySetAsSeries(high, false);
   ArraySetAsSeries(low, false);
   ArraySetAsSeries(close, false);
   ArraySetAsSeries(tick, false);
   ArraySetAsSeries(vol, false);
   ArraySetAsSeries(spr, false);

   if(prev == 0)
     {
      ArrayInitialize(BuyBuf, 0.0);
      ArrayInitialize(SellBuf, 0.0);
      active_count = 0;
      current_lot = InpBaseLot;
      ArrayResize(trades, 500);
     }

   int start = (prev - 1 > InpEnv1Period) ? prev - 1 : InpEnv1Period;

   for(int i = start; i < rates - 1; i++)
     {
      int shift = rates - 1 - i;
      double u1v = iEnvelopes(_Symbol, 0, gP1, 0, gM1, gPR1, InpEnv1Dev, MODE_UPPER, shift);
      double l1v = iEnvelopes(_Symbol, 0, gP1, 0, gM1, gPR1, InpEnv1Dev, MODE_LOWER, shift);
      double u2v = iEnvelopes(_Symbol, 0, gP2, 0, gM2, gPR2, InpEnv2Dev, MODE_UPPER, shift);
      double l2v = iEnvelopes(_Symbol, 0, gP2, 0, gM2, gPR2, InpEnv2Dev, MODE_LOWER, shift);
      double u1prev = iEnvelopes(_Symbol, 0, gP1, 0, gM1, gPR1, InpEnv1Dev, MODE_UPPER, shift + 1);
      double l1prev = iEnvelopes(_Symbol, 0, gP1, 0, gM1, gPR1, InpEnv1Dev, MODE_LOWER, shift + 1);

      if(u1v == 0.0 || u1prev == 0.0)
         continue;

      for(int t = active_count - 1; t >= 0; t--)
        {
         bool hit = false;
         if(trades[t].type == 1 && (low[i] <= trades[t].sl || high[i] >= trades[t].tp))
           {
            current_lot = (low[i] <= trades[t].sl) ? current_lot * InpMartingale : InpBaseLot;
            hit = true;
           }
         else
            if(trades[t].type == -1 && (high[i] >= trades[t].sl || low[i] <= trades[t].tp))
              {
               current_lot = (high[i] >= trades[t].sl) ? current_lot * InpMartingale : InpBaseLot;
               hit = true;
              }
         if(hit)
           {
            trades[t] = trades[active_count - 1];
            active_count--;
           }
        }

      bool b = (close[i] > u1v && close[i - 1] <= u1prev);
      bool s = (close[i] < l1v && close[i - 1] >= l1prev);

      if(!InpAllowMultiple)
        {
         for(int t = 0; t < active_count; t++)
           {
            if(trades[t].type == 1)
               b = false;
            if(trades[t].type == -1)
               s = false;
           }
        }

      if(b || s)
        {
         if(active_count >= ArraySize(trades))
            ArrayResize(trades, active_count + 10);
         if(b)
           {
            BuyBuf[i] = low[i] - 10 * _Point;
            trades[active_count].type = 1;
            trades[active_count].entry = close[i];
            trades[active_count].tp = u2v;
            trades[active_count].sl = l1prev;
            trades[active_count].lot = current_lot;
           }
         else
           {
            SellBuf[i] = high[i] + 10 * _Point;
            trades[active_count].type = -1;
            trades[active_count].entry = close[i];
            trades[active_count].tp = l2v;
            trades[active_count].sl = u1prev;
            trades[active_count].lot = current_lot;
           }
         active_count++;
        }
     }
   return(rates);
  }
