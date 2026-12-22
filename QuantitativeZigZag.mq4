#property copyright "Evgeniy Koshtenko"
#property link      "https://www.mql5.com/en/users/koshtenko"
#property version   "3.10"
#property strict
#property indicator_chart_window
#property indicator_buffers 3

input int   InpDepth      = 12;            // Depth
input int   InpDeviation  = 5;             // Deviation
input int   InpBackstep   = 3;             // Backstep
input bool  InpShowLabels = true;          // Print wave length on the pivot
input int   InpDotSize    = 3;             // Pivot dot size
input color InpBullColor  = clrLimeGreen;  // Bullish pivot color (lows)
input color InpBearColor  = clrRed;        // Bearish pivot color (highs)

double ZigZagBuffer[];
double HighMapBuffer[];
double LowMapBuffer[];

enum EnSearchMode
  {
   Extremum = 0,
   Bottom   = -1,
   Peak     = 1
  };

struct WaveStats
  {
   double currentLength;
   double maxLength;
   double minLength;
   double avgLength;
   double medianLength;
   int    count;
  };

WaveStats bullishWaves;
WaveStats bearishWaves;

int    lastBars  = 0;
const int ExtRecalc = 3;
const string OBJ_PREFIX = "QAI_";

int OnInit()
  {
   SetIndexBuffer(0, ZigZagBuffer);
   SetIndexBuffer(1, HighMapBuffer);
   SetIndexBuffer(2, LowMapBuffer);
   SetIndexLabel(0, "ZigZag");
   SetIndexStyle(0, DRAW_SECTION, STYLE_SOLID, 2, clrSlateGray);
   SetIndexStyle(1, DRAW_NONE);
   SetIndexStyle(2, DRAW_NONE);
   SetIndexEmptyValue(0, 0.0);
   IndicatorShortName("Quantitative Analysis Indicator");
   lastBars = 0;
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   DeleteObjects();
   Comment("");
   ChartRedraw();
  }

void DeleteObjects()
  {
   int total = ObjectsTotal(0, 0, -1);
   for(int i = total - 1; i >= 0; i--)
     {
      string name = ObjectName(i);
      if(StringFind(name, OBJ_PREFIX) == 0)
         ObjectDelete(name);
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
   if(rates_total < 100)
      return(0);

   int start_series = 0;
   int extreme_counter = 0, extreme_search = Extremum;
   int back = 0, last_high_pos = 0, last_low_pos = 0;
   double val = 0, res = 0;
   double cur_low = 0, cur_high = 0, last_high = 0, last_low = 0;

   if(prev_calculated == 0)
     {
      ArrayInitialize(ZigZagBuffer, 0.0);
      ArrayInitialize(HighMapBuffer, 0.0);
      ArrayInitialize(LowMapBuffer, 0.0);
      start_series = rates_total - 1 - InpDepth;
     }

   if(prev_calculated > 0)
     {
      int scan = 0;
      bool found = false;
      while(scan < 99)
        {
         res = ZigZagBuffer[scan];
         if(res != 0)
           {
            extreme_counter++;
            if(extreme_counter >= ExtRecalc)
              {
               found = true;
               break;
              }
           }
         scan++;
        }
      if(found)
         start_series = scan;
      else
         start_series = scan - 1;
      if(start_series < 0) start_series = 0;
      if(start_series >= rates_total) start_series = rates_total - 1;

      if(LowMapBuffer[start_series] != 0)
        {
         cur_low = LowMapBuffer[start_series];
         last_low_pos = start_series;
         extreme_search = Peak;
        }
      else if(HighMapBuffer[start_series] != 0)
        {
         cur_high = HighMapBuffer[start_series];
         last_high_pos = start_series;
         extreme_search = Bottom;
        }
      else
        {
         extreme_search = Extremum;
        }

      for(int j = start_series - 1; j >= 0; j--)
        {
         ZigZagBuffer[j]  = 0.0;
         LowMapBuffer[j]  = 0.0;
         HighMapBuffer[j] = 0.0;
        }
     }

   for(int i = start_series; i >= 0; i--)
     {
      double minLow = low[i];
      for(int l = 1; l < InpDepth; l++)
        {
         if(i + l >= rates_total) break;
         if(low[i + l] < minLow) minLow = low[i + l];
        }
      val = minLow;
      if(val == last_low)
         val = 0.0;
      else
        {
         last_low = val;
         if((low[i] - val) > InpDeviation * _Point)
            val = 0.0;
         else
           {
            for(back = 1; back <= InpBackstep; back++)
              {
               int older = i + back;
               if(older >= rates_total) break;
               res = LowMapBuffer[older];
               if((res != 0) && (res > val))
                  LowMapBuffer[older] = 0.0;
              }
           }
        }
      if(low[i] == val)
         LowMapBuffer[i] = val;
      else
         LowMapBuffer[i] = 0.0;

      double maxHigh = high[i];
      for(int l = 1; l < InpDepth; l++)
        {
         if(i + l >= rates_total) break;
         if(high[i + l] > maxHigh) maxHigh = high[i + l];
        }
      val = maxHigh;
      if(val == last_high)
         val = 0.0;
      else
        {
         last_high = val;
         if((val - high[i]) > InpDeviation * _Point)
            val = 0.0;
         else
           {
            for(back = 1; back <= InpBackstep; back++)
              {
               int older = i + back;
               if(older >= rates_total) break;
               res = HighMapBuffer[older];
               if((res != 0) && (res < val))
                  HighMapBuffer[older] = 0.0;
              }
           }
        }
      if(high[i] == val)
         HighMapBuffer[i] = val;
      else
         HighMapBuffer[i] = 0.0;
     }

   if(extreme_search == Extremum)
     {
      last_low  = 0;
      last_high = 0;
     }
   else
     {
      last_low  = cur_low;
      last_high = cur_high;
     }

   for(int i = start_series; i >= 0; i--)
     {
      res = 0.0;
      switch(extreme_search)
        {
         case Extremum:
            if(last_low == 0 && last_high == 0)
              {
               if(HighMapBuffer[i] != 0)
                 {
                  last_high      = high[i];
                  last_high_pos  = i;
                  extreme_search = Bottom;
                  ZigZagBuffer[i] = last_high;
                  res = 1;
                 }
               if(LowMapBuffer[i] != 0)
                 {
                  last_low       = low[i];
                  last_low_pos   = i;
                  extreme_search = Peak;
                  ZigZagBuffer[i] = last_low;
                  res = 1;
                 }
              }
            break;

         case Peak:
            if(LowMapBuffer[i] != 0.0 && LowMapBuffer[i] < last_low && HighMapBuffer[i] == 0.0)
              {
               ZigZagBuffer[last_low_pos] = 0.0;
               last_low_pos = i;
               last_low     = LowMapBuffer[i];
               ZigZagBuffer[i] = last_low;
               res = 1;
              }
            if(HighMapBuffer[i] != 0.0 && LowMapBuffer[i] == 0.0)
              {
               last_high      = HighMapBuffer[i];
               last_high_pos  = i;
               ZigZagBuffer[i] = last_high;
               extreme_search = Bottom;
               res = 1;
              }
            break;

         case Bottom:
            if(HighMapBuffer[i] != 0.0 && HighMapBuffer[i] > last_high && LowMapBuffer[i] == 0.0)
              {
               ZigZagBuffer[last_high_pos] = 0.0;
               last_high_pos = i;
               last_high     = HighMapBuffer[i];
               ZigZagBuffer[i] = last_high;
              }
            if(LowMapBuffer[i] != 0.0 && HighMapBuffer[i] == 0.0)
              {
               last_low       = LowMapBuffer[i];
               last_low_pos   = i;
               ZigZagBuffer[i] = last_low;
               extreme_search = Peak;
              }
            break;

         default:
            return(rates_total);
        }
     }

   if(rates_total == lastBars && prev_calculated != 0)
      return(rates_total);
   lastBars = rates_total;

   int pivotIdx[];
   double pivotVal[];
   ArrayResize(pivotIdx, rates_total);
   ArrayResize(pivotVal, rates_total);

   int pivots = 0;
   for(int i = rates_total - 1; i >= 0; i--)
     {
      if(ZigZagBuffer[i] != 0.0)
        {
         pivotIdx[pivots] = i;
         pivotVal[pivots] = ZigZagBuffer[i];
         pivots++;
        }
     }

   CalculateWaveStats(pivotVal, pivots);
   DisplayStats();

   DeleteObjects();
   DrawPivots(time, pivotIdx, pivotVal, pivots);
   ChartRedraw();

   return(rates_total);
  }

void ResetStats(WaveStats &s)
  {
   s.currentLength = 0;
   s.maxLength     = 0;
   s.minLength     = 0;
   s.avgLength     = 0;
   s.medianLength  = 0;
   s.count         = 0;
  }

void CalculateWaveStats(const double &val[], int n)
  {
   ResetStats(bullishWaves);
   ResetStats(bearishWaves);

   if(n < 2)
      return;

   double bullLen[], bearLen[];
   ArrayResize(bullLen, 0);
   ArrayResize(bearLen, 0);

   for(int i = 1; i < n; i++)
     {
      double waveLength = MathAbs(val[i] - val[i - 1]) / _Point;

      if(val[i] > val[i - 1])
        {
         UpdateWaveStats(bullishWaves, waveLength);
         int sz = ArraySize(bullLen);
         ArrayResize(bullLen, sz + 1);
         bullLen[sz] = waveLength;
        }
      else
        {
         UpdateWaveStats(bearishWaves, waveLength);
         int sz = ArraySize(bearLen);
         ArrayResize(bearLen, sz + 1);
         bearLen[sz] = waveLength;
        }
     }

   if(ArraySize(bullLen) > 0)
      bullishWaves.medianLength = CalculateMedian(bullLen);
   if(ArraySize(bearLen) > 0)
      bearishWaves.medianLength = CalculateMedian(bearLen);
  }

void UpdateWaveStats(WaveStats &stats, double length)
  {
   stats.currentLength = length;
   stats.maxLength     = (stats.count == 0) ? length : MathMax(stats.maxLength, length);
   stats.minLength     = (stats.count == 0) ? length : MathMin(stats.minLength, length);
   stats.avgLength     = (stats.avgLength * stats.count + length) / (stats.count + 1);
   stats.count++;
  }

void SortAscending(double &array[])
  {
   int size = ArraySize(array);
   for(int i = 0; i < size - 1; i++)
     {
      for(int j = 0; j < size - i - 1; j++)
        {
         if(array[j] > array[j + 1])
           {
            double tmp = array[j];
            array[j] = array[j + 1];
            array[j + 1] = tmp;
           }
        }
     }
  }

double CalculateMedian(double &array[])
  {
   int size = ArraySize(array);
   if(size == 0)
      return(0);

   SortAscending(array);

   if(size % 2 == 0)
      return((array[size / 2 - 1] + array[size / 2]) / 2.0);
   return(array[size / 2]);
  }

void DisplayStats()
  {
   string info = "=== Quantitative Analysis Indicator (points) ===\n";
   info += "Bullish waves (" + IntegerToString(bullishWaves.count) + "):\n";
   info += StringFormat("  Current:  %.1f\n", bullishWaves.currentLength);
   info += StringFormat("  Max:      %.1f\n", bullishWaves.maxLength);
   info += StringFormat("  Min:      %.1f\n", bullishWaves.minLength);
   info += StringFormat("  Average:  %.1f\n", bullishWaves.avgLength);
   info += StringFormat("  Median:   %.1f\n\n", bullishWaves.medianLength);

   info += "Bearish waves (" + IntegerToString(bearishWaves.count) + "):\n";
   info += StringFormat("  Current:  %.1f\n", bearishWaves.currentLength);
   info += StringFormat("  Max:      %.1f\n", bearishWaves.maxLength);
   info += StringFormat("  Min:      %.1f\n", bearishWaves.minLength);
   info += StringFormat("  Average:  %.1f\n", bearishWaves.avgLength);
   info += StringFormat("  Median:   %.1f", bearishWaves.medianLength);

   Print(info);
  }

void DrawPivots(const datetime &time[],
                const int &idx[],
                const double &val[],
                int n)
  {
   int total = ArraySize(time);

   for(int i = 0; i < n; i++)
     {
      int barPos = idx[i];
      if(barPos < 0 || barPos >= total)
         continue;

      datetime t = time[barPos];

      bool isLow;
      if(i == 0)
         isLow = (n > 1 && val[1] > val[0]);
      else
         isLow = (val[i] < val[i - 1]);
      color dotColor = isLow ? InpBullColor : InpBearColor;

      string dotName = OBJ_PREFIX + "dot_" + IntegerToString(idx[i]);
      ObjectCreate(0, dotName, OBJ_ARROW, 0, t, val[i]);
      ObjectSetInteger(0, dotName, OBJPROP_ARROWCODE, 159);
      ObjectSetInteger(0, dotName, OBJPROP_COLOR, dotColor);
      ObjectSetInteger(0, dotName, OBJPROP_WIDTH, InpDotSize);
      ObjectSetInteger(0, dotName, OBJPROP_ANCHOR, ANCHOR_CENTER);
      ObjectSetInteger(0, dotName, OBJPROP_BACK, false);

      if(InpShowLabels && i > 0)
        {
         double waveLength = MathAbs(val[i] - val[i - 1]) / _Point;
         bool isBull = (val[i] > val[i - 1]);
         string txtName = OBJ_PREFIX + "txt_" + IntegerToString(idx[i]);
         ObjectCreate(0, txtName, OBJ_TEXT, 0, t, val[i]);
         ObjectSetString(0, txtName, OBJPROP_TEXT, StringFormat("%.0f", waveLength));
         ObjectSetInteger(0, txtName, OBJPROP_COLOR, isBull ? InpBullColor : InpBearColor);
         ObjectSetInteger(0, txtName, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(0, txtName, OBJPROP_ANCHOR, isBull ? ANCHOR_LOWER : ANCHOR_UPPER);
        }
     }
  }
