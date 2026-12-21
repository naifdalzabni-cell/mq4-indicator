//+------------------------------------------------------------------+
//|                                     Naif_SwingArrows_Timer.mq4   |
//|                        Non-Repaint Swing Arrows + Candle Timer   |
//+------------------------------------------------------------------+
#property copyright "Naif Custom Indicator"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 2

//--- إعدادات المؤشر القابلة للتعديل
input int    LeftBars       = 12;          // عدد الشموع قبل القمة/القاع (لضبط دقة الإشارة مثل الصورة)
input int    RightBars      = 0;           // عدد شموع التأكيد بعد القمة/القاع (لمنع الاختفاء نهائياً)
input color  SellArrowColor = clrRed;      // لون سهم القمة (أحمر)
input color  BuyArrowColor  = clrAqua;     // لون سهم القاع (أزرق سماوي)
input int    ArrowSize      = 2;           // حجم السهم
input int    ArrowOffset    = 15;          // مسافة السهم عن ذيل الشمعة بالنقاط
input bool   ShowTimer      = true;        // إظهار عداد الوقت <--00:56
input color  TimerColor     = clrTomato;   // لون عداد الوقت
input int    TimerFontSize  = 10;          // حجم خط العداد

//--- مصفوفات الرسم
double SellBuffer[];
double BuyBuffer[];

string TimerObjName = "Naif_Candle_Timer_Label";

//+------------------------------------------------------------------+
//| تهيئة المؤشر                                                     |
//+------------------------------------------------------------------+
int OnInit()
  {
   IndicatorBuffers(2);

   // إعداد سهم القمة (أحمر)
   SetIndexBuffer(0, SellBuffer);
   SetIndexStyle(0, DRAW_ARROW, STYLE_SOLID, ArrowSize, SellArrowColor);
   SetIndexArrow(0, 234); // كود السهم الهابط الممتلئ نفس الصورة
   SetIndexEmptyValue(0, 0.0);

   // إعداد سهم القاع (أزرق سماوي)
   SetIndexBuffer(1, BuyBuffer);
   SetIndexStyle(1, DRAW_ARROW, STYLE_SOLID, ArrowSize, BuyArrowColor);
   SetIndexArrow(1, 233); // كود السهم الصاعد الممتلئ نفس الصورة
   SetIndexEmptyValue(1, 0.0);

   EventSetTimer(1); // تحديث العداد كل ثانية
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| تنظيف الشارت عند إزالة المؤشر                                   |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectDelete(0, TimerObjName);
  }

//+------------------------------------------------------------------+
//| دالة الحساب الرئيسية (Non-Repaint 100%)                          |
//+------------------------------------------------------------------+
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

   // نبدأ الفحص من الشمعة المؤكدة (RightBars) لضمان عدم اختفاء السهم أبداً
   for(int i = limit; i >= RightBars; i--)
     {
      if(i + LeftBars >= rates_total) continue;

      bool isSwingHigh = true;
      bool isSwingLow  = true;

      // فحص الشموع على اليسار
      for(int l = 1; l <= LeftBars; l++)
        {
         if(high[i + l] >= high[i]) isSwingHigh = false;
         if(low[i + l]  <= low[i])  isSwingLow  = false;
        }

      // فحص الشموع المؤكدة على اليمين
      for(int r = 1; r <= RightBars; r++)
        {
         if(high[i - r] > high[i]) isSwingHigh = false;
         if(low[i - r]  < low[i])  isSwingLow  = false;
        }

      // تثبيت السهم بشكل نهائي عند تحقق الشرط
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

//+------------------------------------------------------------------+
//| تحديث العداد كل ثانية حتى لو لم يتحرك السعر                       |
//+------------------------------------------------------------------+
void OnTimer()
  {
   UpdateCandleTimer();
  }

//+------------------------------------------------------------------+
//| رسم وتحديث عداد الوقت المتبقي للشمعة <--00:56                    |
//+------------------------------------------------------------------+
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
//+------------------------------------------------------------------+
