#property copyright "MQL4 fix — Ultimate Trading Tools"
#property link      "https://ultimatetrading.tools"
#property version   "2.13"
#property strict
#property description "Candlestick reversal patterns with EMA-slope filter and invalidation lines."

#property indicator_chart_window
#property indicator_buffers 2
#property indicator_color1  clrLime
#property indicator_color2  clrRed
#property indicator_width1  2
#property indicator_width2  2

input int    HistoryBars       = 500;
input bool   NonRepaintMode    = false;
input bool   ShowLabels        = true;
input bool   ShowArrows        = true;
input bool   ShowLines         = true;
input bool   DeleteInvalidated = true;
input bool   RussianLabels     = false;
input int    LabelFontSize     = 8;
input string LabelFont         = "Arial";
input bool   UseATROffset      = true;
input int    ATRPeriod         = 14;
input double LabelATRMult      = 0.75;
input double ArrowATRMult      = 0.30;
input color  BullLineColor     = clrYellow;
input color  BearLineColor     = clrLightBlue;
input color  DeadBullColor     = clrDarkBlue;
input color  DeadBearColor     = clrBlack;
input bool   AlertPopup        = false;
input bool   AlertPush         = false;

#define PFX "BHP2_"

double   BullBuf[];
double   BearBuf[];

struct SignalRec
  {
   datetime          anchor;
   datetime          detect;
   double            level;
   int               dir;
   string            id;
   bool              active;
  };
SignalRec g_sig[];

datetime g_lastBar       = 0;
datetime g_lastBuyAlert  = 0;
datetime g_lastSellAlert = 0;

enum PAT
  {
   PAT_BULL_HARAMI  = 0,
   PAT_BULL_CROSS   = 1,
   PAT_BULL_ENGULF  = 2,
   PAT_BULL_PIERCE  = 3,
   PAT_MORNING_STAR = 4,
   PAT_HAMMER       = 5,
   PAT_BEAR_HARAMI  = 6,
   PAT_BEAR_CROSS   = 7,
   PAT_BEAR_ENGULF  = 8,
   PAT_DARK_CLOUD   = 9,
   PAT_EVENING_STAR = 10,
   PAT_SHOOTER      = 11,
   PAT_HANGING_MAN  = 12
  };

string PatText(const PAT p)
  {
   if(RussianLabels)
     {
      switch(p)
        {
         case PAT_BULL_HARAMI:  return("Харами - Восходящий Тренд");
         case PAT_BULL_CROSS:   return("Проникающая линия - BUY");
         case PAT_BULL_ENGULF:  return("Поглощение - BUY");
         case PAT_BULL_PIERCE:  return("Просвет облаков - Разворот тренда на восходящий");
         case PAT_MORNING_STAR: return("Утреняя Звезда - Сильный сигнал нижнего разворота");
         case PAT_HAMMER:       return("Молот - Возможен разворот тренда на восходящий");
         case PAT_BEAR_HARAMI:  return("Харами - Нисходящий Тренд");
         case PAT_BEAR_CROSS:   return("Проникающая линия - SELL");
         case PAT_BEAR_ENGULF:  return("Поглощение - SELL");
         case PAT_DARK_CLOUD:   return("Темные облака - Разворот тренда на нисходящий");
         case PAT_EVENING_STAR: return("Вечерняя звезда - Сильный сигнал верхнего разворота");
         case PAT_SHOOTER:      return("Падающая звезда - Возможно окончание роста цен");
         case PAT_HANGING_MAN:  return("Повешенный - Попытка изменить тренд");
        }
      return("");
     }

   switch(p)
     {
      case PAT_BULL_HARAMI:  return("Harami - Uptrend");
      case PAT_BULL_CROSS:   return("Piercing Line - BUY");
      case PAT_BULL_ENGULF:  return("Engulfing - BUY");
      case PAT_BULL_PIERCE:  return("Break in the Clouds - Trend reversal to up");
      case PAT_MORNING_STAR: return("Morning Star - Strong bottom reversal signal");
      case PAT_HAMMER:       return("Hammer - Possible trend reversal to up");
      case PAT_BEAR_HARAMI:  return("Harami - Downtrend");
      case PAT_BEAR_CROSS:   return("Piercing Line - SELL");
      case PAT_BEAR_ENGULF:  return("Engulfing - SELL");
      case PAT_DARK_CLOUD:   return("Dark Clouds - Trend reversal to down");
      case PAT_EVENING_STAR: return("Evening Star - Strong top reversal signal");
      case PAT_SHOOTER:      return("Shooting Star - Price rise may be ending");
      case PAT_HANGING_MAN:  return("Hanging Man - Attempt to change the trend");
     }
   return("");
  }

color PatColor(const PAT p)
  {
   switch(p)
     {
      case PAT_BULL_HARAMI:
      case PAT_BEAR_HARAMI:  return(clrLime);
      case PAT_BULL_CROSS:
      case PAT_BEAR_CROSS:   return(clrAqua);
      case PAT_BULL_ENGULF:  return(clrYellow);
      case PAT_BEAR_ENGULF:  return(clrRoyalBlue);
      case PAT_BULL_PIERCE:
      case PAT_DARK_CLOUD:   return(clrWhite);
      case PAT_MORNING_STAR:
      case PAT_EVENING_STAR: return(clrMagenta);
      case PAT_HAMMER:
      case PAT_HANGING_MAN:  return(clrYellow);
      case PAT_SHOOTER:      return(clrOrangeRed);
     }
   return(clrWhite);
  }

void PurgeObjects()
  {
   for(int i = ObjectsTotal(0, -1, -1) - 1; i >= 0; i--)
     {
      string nm = ObjectName(0, i, -1, -1);
      if(StringFind(nm, PFX) == 0)
         ObjectDelete(0, nm);
     }
  }

void KillSignalObjects(const string id)
  {
   ObjectDelete(0, PFX + "T" + id);
   ObjectDelete(0, PFX + "A" + id);
   ObjectDelete(0, PFX + "L" + id);
  }

void DrawText(const string id, const datetime tm, const double pr,
              const string txt, const color clr)
  {
   string nm = PFX + "T" + id;
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_TEXT, 0, tm, pr);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, tm);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, pr);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetString(0, nm, OBJPROP_FONT, LabelFont);
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, LabelFontSize);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void DrawArrow(const string id, const datetime tm, const double pr,
               const int code, const color clr)
  {
   string nm = PFX + "A" + id;
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_ARROW, 0, tm, pr);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, tm);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, pr);
   ObjectSetInteger(0, nm, OBJPROP_ARROWCODE, code);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void DrawLine(const string id, const datetime t1, const double p1,
              const datetime t2, const color clr)
  {
   string nm = PFX + "L" + id;
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_TREND, 0, t1, p1, t2, p1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p1);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

double LabelOffset(const double atr)
  {
   if(UseATROffset && atr > 0.0)
      return(atr * LabelATRMult);

   int a;
   switch(Period())
     {
      case PERIOD_M1:  a = 10; break;
      case PERIOD_M5:  a = 15; break;
      case PERIOD_M15: a = 7;  break;
      case PERIOD_M30: a = 20; break;
      case PERIOD_H1:  a = 25; break;
      case PERIOD_H4:  a = 30; break;
      case PERIOD_D1:  a = 35; break;
      case PERIOD_W1:  a = 40; break;
      case PERIOD_MN1: a = 45; break;
      default:         a = 20; break;
     }
   return(a * Point);
  }

double ArrowOffset(const double atr)
  {
   if(UseATROffset && atr > 0.0)
      return(atr * ArrowATRMult);

   int b;
   switch(Period())
     {
      case PERIOD_M1:  b = 3;  break;
      case PERIOD_M5:  b = 5;  break;
      case PERIOD_M15: b = 3;  break;
      case PERIOD_M30: b = 10; break;
      case PERIOD_H1:  b = 15; break;
      case PERIOD_H4:  b = 20; break;
      case PERIOD_D1:  b = 25; break;
      case PERIOD_W1:  b = 30; break;
      case PERIOD_MN1: b = 35; break;
      default:         b = 10; break;
     }
   return(b * Point);
  }

int OnInit()
  {
   SetIndexBuffer(0, BullBuf);
   SetIndexStyle(0, DRAW_ARROW);
   SetIndexArrow(0, 241);
   SetIndexEmptyValue(0, 0.0);
   SetIndexLabel(0, "Bull Pattern");

   SetIndexBuffer(1, BearBuf);
   SetIndexStyle(1, DRAW_ARROW);
   SetIndexArrow(1, 242);
   SetIndexEmptyValue(1, 0.0);
   SetIndexLabel(1, "Bear Pattern");

   IndicatorShortName("Bheurekso Pattern 2");
   IndicatorDigits(Digits);

   ArrayResize(g_sig, 0);
   g_lastBar       = 0;
   g_lastBuyAlert  = 0;
   g_lastSellAlert = 0;
   PurgeObjects();

   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   PurgeObjects();
   ChartRedraw();
  }

void AddSignal(const PAT p, const int dir, const datetime anchor,
               const double level, const datetime nowTime,
               const double labOff, const double arrOff,
               const double anchorPrice)
  {
   string id = IntegerToString((int)p) + "_" + IntegerToString((long)anchor);

   for(int i = ArraySize(g_sig) - 1; i >= 0; i--)
      if(g_sig[i].id == id)
         return;

   int sz = ArraySize(g_sig);
   ArrayResize(g_sig, sz + 1);
   g_sig[sz].anchor = anchor;
   g_sig[sz].detect = nowTime;
   g_sig[sz].level  = level;
   g_sig[sz].dir    = dir;
   g_sig[sz].id     = id;
   g_sig[sz].active = true;

   color pc = PatColor(p);

   if(ShowLabels)
     {
      double ty = (dir > 0) ? anchorPrice - labOff : anchorPrice + labOff;
      DrawText(id, anchor, ty, PatText(p), pc);
     }
   if(ShowLines)
      DrawLine(id, anchor, level, nowTime, (dir > 0) ? BullLineColor : BearLineColor);
  }

void PurgeDetectedAt(const datetime dt)
  {
   for(int i = ArraySize(g_sig) - 1; i >= 0; i--)
     {
      if(g_sig[i].detect != dt)
         continue;

      KillSignalObjects(g_sig[i].id);
      int last = ArraySize(g_sig) - 1;
      for(int j = i; j < last; j++)
         g_sig[j] = g_sig[j + 1];
      ArrayResize(g_sig, last);
     }
  }

void DoAlert(const string side, const datetime bt)
  {
   if(!AlertPopup && !AlertPush)
      return;

   if(side == "BUY")
     {
      if(bt == g_lastBuyAlert) return;
      g_lastBuyAlert = bt;
     }
   else
     {
      if(bt == g_lastSellAlert) return;
      g_lastSellAlert = bt;
     }

   string msg = StringFormat("Bheurekso Pattern 2 | %s %s | %s signal",
                             Symbol(), EnumToString((ENUM_TIMEFRAMES)Period()), side);
   if(AlertPopup) Alert(msg);
   if(AlertPush)  SendNotification(msg);
  }

void ScanBar(const int shift)
  {
   int s1 = shift + 1, s2 = shift + 2, s3 = shift + 3;

   double e0 = iMA(NULL, 0, 5, 0, MODE_EMA, PRICE_CLOSE, shift);
   double e1 = iMA(NULL, 0, 5, 0, MODE_EMA, PRICE_CLOSE, s1);
   double e2 = iMA(NULL, 0, 5, 0, MODE_EMA, PRICE_CLOSE, s2);
   double e3 = iMA(NULL, 0, 5, 0, MODE_EMA, PRICE_CLOSE, s3);

   bool up   = (e0 > e1 && e1 > e2 && e2 > e3);
   bool down = (e0 < e1 && e1 < e2 && e2 < e3);

   double atrv   = iATR(NULL, 0, ATRPeriod, shift);
   double labOff = LabelOffset(atrv);
   double arrOff = ArrowOffset(atrv);

   bool BullHarami = (down && Open[s2] > Close[s2] && Open[s1] > Close[s2] &&
                      Close[s1] < Open[s2] && Close[s1] > Open[s1]);

   bool BullCross  = (Open[s2] > Close[s2] && Open[s1] > Close[s2] &&
                      Open[s1] < Open[s2] && Close[s1] > Open[s2]);

   bool BullEngulf = (Close[s2] < Open[s2] && Open[s1] < Close[s2] &&
                      Close[s1] > Open[s2]);

   bool BullPierce = false;
   if(!BullEngulf)
      BullPierce = (Close[s2] < Open[s2] && Close[s1] > Open[s1] &&
                    Open[s1] < Close[s2] &&
                    Close[s1] > Close[s2] + ((Open[s2] - Close[s2]) / 2.0));

   bool MorningStar = (Close[s3] < Open[s3] && Open[s2] < Close[s3] &&
                       Close[s2] < Close[s3] &&
                       Open[s1] > Close[s2] && Open[s1] > Open[s2] &&
                       Close[s1] >= Close[s3]);

   bool BearHarami = (up && Open[s2] < Close[s2] && Open[s1] < Close[s2] &&
                      Close[s1] > Open[s2] && Close[s1] < Open[s1]);

   bool BearCross  = (Open[s2] < Close[s2] && Open[s1] < Close[s2] &&
                      Open[s1] > Open[s2] && Close[s1] < Open[s2]);

   bool BearEngulf = (Close[s2] > Open[s2] && Close[s1] < Open[s1] &&
                      Open[s1] > Close[s2] && Close[s1] < Open[s2]);

   bool DarkCloud = false;
   if(!BearEngulf)
      DarkCloud = (Close[s2] > Open[s2] && Open[s1] > Close[s2] &&
                   Close[s1] < Close[s2] - ((Close[s2] - Open[s2]) / 2.0));

   bool EveningStar = (Close[s3] > Open[s3] && Open[s2] > Close[s3] &&
                       Close[s2] > Close[s3] &&
                       Open[s1] < Close[s2] && Open[s1] < Open[s2] &&
                       Close[s1] < Close[s3]);

   bool Hammer = (Open[s1] - Low[s1] > MathMax(High[s1] - Close[s1], Close[s1] - Open[s1]) * 3.0) &&
                 (Close[s1] - Low[s1] > MathMax(High[s1] - Close[s1], Close[s1] - Open[s1]) * 3.0);

   bool Shooter = up &&
                  (High[s1] - Open[s1] > MathMax(Close[s1] - Low[s1], Open[s1] - Close[s1]) * 3.0) &&
                  (High[s1] - Close[s1] > MathMax(Close[s1] - Low[s1], Open[s1] - Close[s1]) * 3.0);

   bool bullConfirm = (Close[shift] > Close[s1] && Close[shift] > Open[s1]);
   bool bearConfirm = (Close[shift] < Close[s1] && Close[shift] < Open[s1]);

   datetime nowT = Time[shift];
   bool fired = false;

   if(bullConfirm)
     {
      if(BullHarami)  { AddSignal(PAT_BULL_HARAMI,  +1, Time[s1], Low[s1], nowT, labOff, arrOff, Low[s1]); fired = true; }
      if(BullCross)   { AddSignal(PAT_BULL_CROSS,   +1, Time[s1], Low[s1], nowT, labOff, arrOff, Low[s1]); fired = true; }
      if(BullEngulf)  { AddSignal(PAT_BULL_ENGULF,  +1, Time[s1], Low[s1], nowT, labOff, arrOff, Low[s1]); fired = true; }
      if(BullPierce)  { AddSignal(PAT_BULL_PIERCE,  +1, Time[s1], Low[s1], nowT, labOff, arrOff, Low[s1]); fired = true; }
      if(MorningStar) { AddSignal(PAT_MORNING_STAR, +1, Time[s2], Low[s2], nowT, labOff, arrOff, Low[s2]); fired = true; }
     }
   if(Hammer && down && bullConfirm)
     {
      AddSignal(PAT_HAMMER, +1, Time[s1], Low[s1], nowT, labOff, arrOff, Low[s1]);
      fired = true;
     }

   if(fired)
     {
      BullBuf[shift] = Low[shift] - arrOff;
      DoAlert("BUY", Time[shift]);
     }

   fired = false;

   if(bearConfirm)
     {
      if(BearHarami)  { AddSignal(PAT_BEAR_HARAMI,  -1, Time[s1], High[s1], nowT, labOff, arrOff, High[s1]); fired = true; }
      if(BearCross)   { AddSignal(PAT_BEAR_CROSS,   -1, Time[s1], High[s1], nowT, labOff, arrOff, High[s1]); fired = true; }
      if(BearEngulf)  { AddSignal(PAT_BEAR_ENGULF,  -1, Time[s1], High[s1], nowT, labOff, arrOff, High[s1]); fired = true; }
      if(DarkCloud)   { AddSignal(PAT_DARK_CLOUD,   -1, Time[s1], High[s1], nowT, labOff, arrOff, High[s1]); fired = true; }
      if(EveningStar) { AddSignal(PAT_EVENING_STAR, -1, Time[s2], High[s2], nowT, labOff, arrOff, High[s2]); fired = true; }
      if(Shooter)     { AddSignal(PAT_SHOOTER,      -1, Time[s1], High[s1], nowT, labOff, arrOff, High[s1]); fired = true; }
     }
   if(Hammer && up && bearConfirm)
     {
      AddSignal(PAT_HANGING_MAN, -1, Time[s1], High[s1], nowT, labOff, arrOff, High[s1]);
      fired = true;
     }

   if(fired)
     {
      BearBuf[shift] = High[shift] + arrOff;
      DoAlert("SELL", Time[shift]);
     }
  }

void ScanPatternAnchor(const int a)
  {
   if(!ShowArrows)
      return;

   int s1 = a, s2 = a + 1, s3 = a + 2;

   double e0 = iMA(NULL, 0, 5, 0, MODE_EMA, PRICE_CLOSE, a);
   double e1 = iMA(NULL, 0, 5, 0, MODE_EMA, PRICE_CLOSE, a + 1);
   double e2 = iMA(NULL, 0, 5, 0, MODE_EMA, PRICE_CLOSE, a + 2);
   double e3 = iMA(NULL, 0, 5, 0, MODE_EMA, PRICE_CLOSE, a + 3);

   bool up   = (e0 > e1 && e1 > e2 && e2 > e3);
   bool down = (e0 < e1 && e1 < e2 && e2 < e3);

   double atrv   = iATR(NULL, 0, ATRPeriod, a);
   double arrOff = ArrowOffset(atrv);

   bool BullHarami = (down && Open[s2] > Close[s2] && Open[s1] > Close[s2] &&
                      Close[s1] < Open[s2] && Close[s1] > Open[s1]);

   bool BullCross  = (Open[s2] > Close[s2] && Open[s1] > Close[s2] &&
                      Open[s1] < Open[s2] && Close[s1] > Open[s2]);

   bool BullEngulf = (Close[s2] < Open[s2] && Open[s1] < Close[s2] &&
                      Close[s1] > Open[s2]);

   bool BullPierce = false;
   if(!BullEngulf)
      BullPierce = (Close[s2] < Open[s2] && Close[s1] > Open[s1] &&
                    Open[s1] < Close[s2] &&
                    Close[s1] > Close[s2] + ((Open[s2] - Close[s2]) / 2.0));

   bool MorningStar = (Close[s3] < Open[s3] && Open[s2] < Close[s3] &&
                       Close[s2] < Close[s3] &&
                       Open[s1] > Close[s2] && Open[s1] > Open[s2] &&
                       Close[s1] >= Close[s3]);

   bool BearHarami = (up && Open[s2] < Close[s2] && Open[s1] < Close[s2] &&
                      Close[s1] > Open[s2] && Close[s1] < Open[s1]);

   bool BearCross  = (Open[s2] < Close[s2] && Open[s1] < Close[s2] &&
                      Open[s1] > Open[s2] && Close[s1] < Open[s2]);

   bool BearEngulf = (Close[s2] > Open[s2] && Close[s1] < Open[s1] &&
                      Open[s1] > Close[s2] && Close[s1] < Open[s2]);

   bool DarkCloud = false;
   if(!BearEngulf)
      DarkCloud = (Close[s2] > Open[s2] && Open[s1] > Close[s2] &&
                   Close[s1] < Close[s2] - ((Close[s2] - Open[s2]) / 2.0));

   bool EveningStar = (Close[s3] > Open[s3] && Open[s2] > Close[s3] &&
                       Close[s2] > Close[s3] &&
                       Open[s1] < Close[s2] && Open[s1] < Open[s2] &&
                       Close[s1] < Close[s3]);

   bool Hammer = (Open[s1] - Low[s1] > MathMax(High[s1] - Close[s1], Close[s1] - Open[s1]) * 3.0) &&
                 (Close[s1] - Low[s1] > MathMax(High[s1] - Close[s1], Close[s1] - Open[s1]) * 3.0);

   bool Shooter = up &&
                  (High[s1] - Open[s1] > MathMax(Close[s1] - Low[s1], Open[s1] - Close[s1]) * 3.0) &&
                  (High[s1] - Close[s1] > MathMax(Close[s1] - Low[s1], Open[s1] - Close[s1]) * 3.0);

   if(BullHarami)
      DrawArrow(IntegerToString((int)PAT_BULL_HARAMI) + "_" + IntegerToString((long)Time[a]),
                Time[a], Low[a] - arrOff, 241, PatColor(PAT_BULL_HARAMI));
   if(BullCross)
      DrawArrow(IntegerToString((int)PAT_BULL_CROSS) + "_" + IntegerToString((long)Time[a]),
                Time[a], Low[a] - arrOff, 241, PatColor(PAT_BULL_CROSS));
   if(BullEngulf)
      DrawArrow(IntegerToString((int)PAT_BULL_ENGULF) + "_" + IntegerToString((long)Time[a]),
                Time[a], Low[a] - arrOff, 241, PatColor(PAT_BULL_ENGULF));
   if(BullPierce)
      DrawArrow(IntegerToString((int)PAT_BULL_PIERCE) + "_" + IntegerToString((long)Time[a]),
                Time[a], Low[a] - arrOff, 241, PatColor(PAT_BULL_PIERCE));
   if(MorningStar)
      DrawArrow(IntegerToString((int)PAT_MORNING_STAR) + "_" + IntegerToString((long)Time[a + 1]),
                Time[a + 1], Low[a + 1] - arrOff, 241, PatColor(PAT_MORNING_STAR));
   if(Hammer && down)
      DrawArrow(IntegerToString((int)PAT_HAMMER) + "_" + IntegerToString((long)Time[a]),
                Time[a], Low[a] - arrOff, 241, PatColor(PAT_HAMMER));

   if(BearHarami)
      DrawArrow(IntegerToString((int)PAT_BEAR_HARAMI) + "_" + IntegerToString((long)Time[a]),
                Time[a], High[a] + arrOff, 242, PatColor(PAT_BEAR_HARAMI));
   if(BearCross)
      DrawArrow(IntegerToString((int)PAT_BEAR_CROSS) + "_" + IntegerToString((long)Time[a]),
                Time[a], High[a] + arrOff, 242, PatColor(PAT_BEAR_CROSS));
   if(BearEngulf)
      DrawArrow(IntegerToString((int)PAT_BEAR_ENGULF) + "_" + IntegerToString((long)Time[a]),
                Time[a], High[a] + arrOff, 242, PatColor(PAT_BEAR_ENGULF));
   if(DarkCloud)
      DrawArrow(IntegerToString((int)PAT_DARK_CLOUD) + "_" + IntegerToString((long)Time[a]),
                Time[a], High[a] + arrOff, 242, PatColor(PAT_DARK_CLOUD));
   if(EveningStar)
      DrawArrow(IntegerToString((int)PAT_EVENING_STAR) + "_" + IntegerToString((long)Time[a + 1]),
                Time[a + 1], High[a + 1] + arrOff, 242, PatColor(PAT_EVENING_STAR));
   if(Shooter)
      DrawArrow(IntegerToString((int)PAT_SHOOTER) + "_" + IntegerToString((long)Time[a]),
                Time[a], High[a] + arrOff, 242, PatColor(PAT_SHOOTER));
   if(Hammer && up)
      DrawArrow(IntegerToString((int)PAT_HANGING_MAN) + "_" + IntegerToString((long)Time[a]),
                Time[a], High[a] + arrOff, 242, PatColor(PAT_HANGING_MAN));
  }

void UpdateSignals()
  {
   double px = Close[0];
   int total = ArraySize(g_sig);

   for(int i = 0; i < total; i++)
     {
      if(!g_sig[i].active)
         continue;

      bool broken = (g_sig[i].dir > 0) ? (px < g_sig[i].level)
                                       : (px > g_sig[i].level);

      if(broken)
        {
         g_sig[i].active = false;

         if(DeleteInvalidated)
           {
            KillSignalObjects(g_sig[i].id);
           }
         else
           {
            color dead = (g_sig[i].dir > 0) ? DeadBullColor : DeadBearColor;

            string ln = PFX + "L" + g_sig[i].id;
            if(ObjectFind(0, ln) >= 0)
              {
               ObjectSetInteger(0, ln, OBJPROP_COLOR, dead);
               ObjectSetInteger(0, ln, OBJPROP_STYLE, STYLE_DASHDOT);
              }
            string tx = PFX + "T" + g_sig[i].id;
            if(ObjectFind(0, tx) >= 0)
               ObjectSetInteger(0, tx, OBJPROP_COLOR, dead);
            string ar = PFX + "A" + g_sig[i].id;
            if(ObjectFind(0, ar) >= 0)
               ObjectSetInteger(0, ar, OBJPROP_COLOR, dead);
           }
        }
      else if(ShowLines)
        {
         string ln2 = PFX + "L" + g_sig[i].id;
         if(ObjectFind(0, ln2) >= 0)
           {
            ObjectSetInteger(0, ln2, OBJPROP_TIME, 1, Time[0]);
            ObjectSetDouble(0, ln2, OBJPROP_PRICE, 1, g_sig[i].level);
           }
        }
     }

   if(total > 400)
     {
      SignalRec tmp[];
      int k = 0;
      ArrayResize(tmp, total);
      for(int i = 0; i < total; i++)
         if(g_sig[i].active)
           {
            tmp[k] = g_sig[i];
            k++;
           }
      ArrayResize(tmp, k);
      ArrayResize(g_sig, k);
      for(int j = 0; j < k; j++)
         g_sig[j] = tmp[j];
     }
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
   int scan = (HistoryBars > 10) ? HistoryBars : 10;
   if(scan > rates_total - 6)
      scan = rates_total - 6;
   if(scan < 5 || rates_total < ATRPeriod + 6)
      return(0);

   bool firstRun = (prev_calculated == 0);
   if(firstRun)
     {
      ArrayInitialize(BullBuf, 0.0);
      ArrayInitialize(BearBuf, 0.0);
      ArrayResize(g_sig, 0);
      PurgeObjects();
      g_lastBar = 0;
     }

   bool newBar = (g_lastBar != Time[0]);

   int from = -1, to = 0;
   if(firstRun)
     {
      from = scan;
      to   = NonRepaintMode ? 1 : 0;
     }
   else if(newBar)
     {
      from = 1;
      to   = NonRepaintMode ? 1 : 0;
     }
   else if(!NonRepaintMode)
     {
      from = 0;
      to   = 0;
     }

   if(!firstRun && from >= 0)
     {
      for(int s = from; s >= to; s--)
        {
         PurgeDetectedAt(Time[s]);
         BullBuf[s] = 0.0;
         BearBuf[s] = 0.0;
        }
     }

   for(int shift = from; shift >= to && shift >= 0; shift--)
     {
      ScanPatternAnchor(shift);
      ScanBar(shift);
     }

   if(newBar)
      g_lastBar = Time[0];

   UpdateSignals();

   return(rates_total);
  }
