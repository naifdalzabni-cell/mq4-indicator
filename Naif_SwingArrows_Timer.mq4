//+------------------------------------------------------------------+
//|                                     Naif_SwingArrows_Timer.mq4   |
//|                        Non-Repaint Swing Arrows + Candle Timer   |
//+------------------------------------------------------------------+
#property copyright "Naif Custom Indicator"
#property version   "1.01"
#property strict
#property indicator_chart_window
#property indicator_buffers 2

//--- إعدادات المؤشر القابلة للتعديل
input int    LeftBars       = 12;          // عدد الشموع قبل القمة/القاع (لضبط دقة الإشارة مثل الصورة)
input int    RightBars      = 3;           // عدد شموع التأكيد بعد القمة/القاع (لمنع الاختفاء نهائياً)
input color  SellArrowColor = clrRed;      // لون سهم القمة (أحمر)
input color  BuyArrowColor  = clrAqua;     // لون سهم القاع (أزرق سماوي)
input int    ArrowSize      = 2;           // حجم السهم
input int    ArrowOffset    = 15;          // مسافة السهم عن ذيل الشمعة بالنقاط
input bool   ShowTimer      = true;        // إظهار عداد الوقت <--00:56
input color  TimerColor     = clrTomato;   // لون عداد الوقت
input int    TimerFontSize  = 10;          // حجم خط العداد
input bool   EnableTelegram   = true;
input string TelegramBotToken = "";
input string TelegramChatId   = "";

//--- مصفوفات الرسم
double SellBuffer[];
double BuyBuffer[];

string TimerObjName = "Naif_Candle_Timer_Label";
datetime LastSellAlertTime = 0;
datetime LastBuyAlertTime  = 0;
bool AlertsInitialized = false;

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

string UrlEncode(const string text)
  {
   string encoded = "";
   for(int i = 0; i < StringLen(text); i++)
     {
      ushort ch = StringGetCharacter(text, i);
      if((ch >= 48 && ch <= 57) ||
         (ch >= 65 && ch <= 90) ||
         (ch >= 97 && ch <= 122) ||
         ch == 45 || ch == 46 || ch == 95 || ch == 126)
        {
         encoded += StringSubstr(text, i, 1);
        }
      else if(ch <= 127)
        {
         encoded += StringFormat("%%%02X", ch);
        }
      else
        {
         encoded += "?";
        }
     }
   return(encoded);
  }

void SendSwingTelegramAlert(const bool isSell, const int barIndex)
  {
   if(!EnableTelegram || TelegramBotToken == "" || TelegramChatId == "")
      return;

   string direction = isSell ? "SELL" : "BUY";
   string price = isSell ? DoubleToString(High[barIndex], Digits()) : DoubleToString(Low[barIndex], Digits());
   string text = StringFormat("Naif Swing %s\nSymbol: %s\nTimeframe: %d\nTime: %s\nPrice: %s",
                              direction, Symbol(), Period(),
                              TimeToString(Time[barIndex], TIME_DATE | TIME_SECONDS), price);

   string url = "https://api.telegram.org/bot" + TelegramBotToken + "/sendMessage";
   string headers = "Content-Type: application/x-www-form-urlencoded";
   string data = "chat_id=" + UrlEncode(TelegramChatId) + "&text=" + UrlEncode(text);
   string response = "";
   int result = WebRequest(url, headers, data, 3000, response);
   if(result != 200)
      Print("Telegram alert failed, error code: ", result);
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

   if(!AlertsInitialized)
     {
      LastSellAlertTime = Time[RightBars];
      LastBuyAlertTime  = Time[RightBars];
      AlertsInitialized = true;
     }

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
        {
         SellBuffer[i] = high[i] + (ArrowOffset * Point);
         if(i == RightBars && Time[i] != LastSellAlertTime)
           {
            LastSellAlertTime = Time[i];
            SendSwingTelegramAlert(true, i);
           }
        }
      else
         SellBuffer[i] = 0.0;

      if(isSwingLow)
        {
         BuyBuffer[i] = low[i] - (ArrowOffset * Point);
         if(i == RightBars && Time[i] != LastBuyAlertTime)
           {
            LastBuyAlertTime = Time[i];
            SendSwingTelegramAlert(false, i);
           }
        }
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
