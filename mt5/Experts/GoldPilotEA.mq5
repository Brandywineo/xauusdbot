#property strict
#property version   "0.1.0"
#property description "GoldPilot XAUUSD EA - demo-first development build"

#include <Trade/Trade.mqh>

input group "GoldPilot identity"
input long   InpMagicNumber = 731201;
input string InpAgentId = "mt5-demo-gold-01";
input string InpApiBaseUrl = "http://127.0.0.1:9009";
input string InpAgentToken = "";

input group "Trading safety"
input bool   InpEnableTrading = false;       // Must be explicitly enabled locally
input double InpFixedLots = 0.01;
input int    InpMaxPositions = 2;
input double InpMaxSpreadPoints = 80;
input double InpMaxDailyLossPercent = 2.0;
input int    InpMaxDeviationPoints = 30;

input group "Hybrid signal"
input ENUM_TIMEFRAMES InpSignalTimeframe = PERIOD_M5;
input int    InpFastEma = 20;
input int    InpSlowEma = 50;
input int    InpRsiPeriod = 14;
input int    InpAtrPeriod = 14;
input int    InpStructureLookback = 12;
input int    InpMinimumSignalScore = 75;

input group "Hybrid trailing"
input double InpInitialStopAtr = 2.0;
input double InpBreakEvenTriggerPoints = 250;
input double InpBreakEvenOffsetPoints = 20;
input double InpAtrTrailMultiplier = 1.8;
input double InpTrailStepPoints = 50;

input group "Telemetry"
input bool   InpEnableTelemetry = true;
input int    InpHeartbeatSeconds = 15;

CTrade g_trade;
int g_fastEmaHandle = INVALID_HANDLE;
int g_slowEmaHandle = INVALID_HANDLE;
int g_rsiHandle = INVALID_HANDLE;
int g_atrHandle = INVALID_HANDLE;
datetime g_lastSignalBar = 0;
double g_dayStartEquity = 0.0;
int g_dayOfYear = -1;
bool g_isHedging = false;

struct SignalResult
{
   int buyScore;
   int sellScore;
   string buyReason;
   string sellReason;
};

bool IsGoldSymbol()
{
   // Supports broker suffixes such as XAUUSD.a or XAUUSDm.
   return (StringFind(_Symbol, "XAUUSD") >= 0 || StringFind(_Symbol, "GOLD") >= 0);
}

double NormalizeVolume(double volume)
{
   double minVol = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxVol = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) return 0.0;
   volume = MathMax(minVol, MathMin(maxVol, volume));
   volume = MathFloor(volume / step) * step;
   int digits = 2;
   if(step < 0.01) digits = 3;
   if(step < 0.001) digits = 4;
   return NormalizeDouble(volume, digits);
}

bool ReadBufferValue(int handle, int shift, double &value)
{
   double values[];
   ArraySetAsSeries(values, true);
   if(CopyBuffer(handle, 0, shift, 1, values) != 1) return false;
   value = values[0];
   return true;
}

bool IsNewSignalBar()
{
   datetime currentBar = iTime(_Symbol, InpSignalTimeframe, 0);
   if(currentBar <= 0 || currentBar == g_lastSignalBar) return false;
   g_lastSignalBar = currentBar;
   return true;
}

void AddReason(string &target, const string reason)
{
   if(target != "") target += ", ";
   target += reason;
}

SignalResult EvaluateSignal()
{
   SignalResult result;
   result.buyScore = 0;
   result.sellScore = 0;
   result.buyReason = "";
   result.sellReason = "";

   double fastEma, slowEma, rsi, atr;
   if(!ReadBufferValue(g_fastEmaHandle, 1, fastEma) ||
      !ReadBufferValue(g_slowEmaHandle, 1, slowEma) ||
      !ReadBufferValue(g_rsiHandle, 1, rsi) ||
      !ReadBufferValue(g_atrHandle, 1, atr) || atr <= 0.0)
      return result;

   double close1 = iClose(_Symbol, InpSignalTimeframe, 1);
   double open1 = iOpen(_Symbol, InpSignalTimeframe, 1);
   double high1 = iHigh(_Symbol, InpSignalTimeframe, 1);
   double low1 = iLow(_Symbol, InpSignalTimeframe, 1);
   double close2 = iClose(_Symbol, InpSignalTimeframe, 2);
   double open2 = iOpen(_Symbol, InpSignalTimeframe, 2);
   double high2 = iHigh(_Symbol, InpSignalTimeframe, 2);
   double low2 = iLow(_Symbol, InpSignalTimeframe, 2);

   if(close1 <= 0 || open1 <= 0 || close2 <= 0 || open2 <= 0) return result;

   bool bullishEngulf = (close1 > open1 && close2 < open2 &&
                         open1 <= close2 && close1 >= open2);
   bool bearishEngulf = (close1 < open1 && close2 > open2 &&
                         open1 >= close2 && close1 <= open2);

   int highIndex = iHighest(_Symbol, InpSignalTimeframe, MODE_HIGH, InpStructureLookback, 2);
   int lowIndex = iLowest(_Symbol, InpSignalTimeframe, MODE_LOW, InpStructureLookback, 2);
   double priorHigh = (highIndex >= 0 ? iHigh(_Symbol, InpSignalTimeframe, highIndex) : 0);
   double priorLow = (lowIndex >= 0 ? iLow(_Symbol, InpSignalTimeframe, lowIndex) : 0);
   bool bullishBreak = (priorHigh > 0 && close1 > priorHigh);
   bool bearishBreak = (priorLow > 0 && close1 < priorLow);

   double candleRange = MathMax(high1 - low1, _Point);
   double lowerWick = MathMin(open1, close1) - low1;
   double upperWick = high1 - MathMax(open1, close1);
   bool bullishRejection = (lowerWick / candleRange >= 0.45 && close1 > open1);
   bool bearishRejection = (upperWick / candleRange >= 0.45 && close1 < open1);

   if(fastEma > slowEma && close1 > fastEma)
   {
      result.buyScore += 20;
      AddReason(result.buyReason, "bullish trend");
   }
   if(fastEma < slowEma && close1 < fastEma)
   {
      result.sellScore += 20;
      AddReason(result.sellReason, "bearish trend");
   }

   if(bullishEngulf)
   {
      result.buyScore += 25;
      AddReason(result.buyReason, "bullish engulfing");
   }
   if(bearishEngulf)
   {
      result.sellScore += 25;
      AddReason(result.sellReason, "bearish engulfing");
   }

   if(bullishBreak)
   {
      result.buyScore += 25;
      AddReason(result.buyReason, "structure breakout");
   }
   if(bearishBreak)
   {
      result.sellScore += 25;
      AddReason(result.sellReason, "structure breakdown");
   }

   if(rsi >= 52.0 && rsi <= 72.0)
   {
      result.buyScore += 15;
      AddReason(result.buyReason, "RSI bullish");
   }
   if(rsi <= 48.0 && rsi >= 28.0)
   {
      result.sellScore += 15;
      AddReason(result.sellReason, "RSI bearish");
   }

   if(bullishRejection)
   {
      result.buyScore += 15;
      AddReason(result.buyReason, "lower-wick rejection");
   }
   if(bearishRejection)
   {
      result.sellScore += 15;
      AddReason(result.sellReason, "upper-wick rejection");
   }

   return result;
}

int CountOwnedPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
         count++;
   }
   return count;
}

bool HasAnySymbolPosition()
{
   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol) return true;
   }
   return false;
}

bool DailyLossLimitReached()
{
   MqlDateTime now;
   TimeToStruct(TimeCurrent(), now);
   if(now.day_of_year != g_dayOfYear)
   {
      g_dayOfYear = now.day_of_year;
      g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   }
   if(g_dayStartEquity <= 0.0) return true;
   double lossPercent = (g_dayStartEquity - AccountInfoDouble(ACCOUNT_EQUITY)) /
                        g_dayStartEquity * 100.0;
   return (lossPercent >= InpMaxDailyLossPercent);
}

bool EntryGuardsPass()
{
   if(!InpEnableTrading) return false;
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)) return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED) || !TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!IsGoldSymbol()) return false;

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return false;
   double spreadPoints = (tick.ask - tick.bid) / _Point;
   if(spreadPoints > InpMaxSpreadPoints) return false;
   if(DailyLossLimitReached()) return false;
   if(CountOwnedPositions() >= InpMaxPositions) return false;

   // Netting merges same-symbol exposure. Do not share an aggregated position with
   // InvestFund, manual trades, or another EA.
   if(!g_isHedging && HasAnySymbolPosition()) return false;
   return true;
}

bool OpenBuy(double atr)
{
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return false;
   double volume = NormalizeVolume(InpFixedLots);
   if(volume <= 0) return false;

   int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDistance = (stopsLevel + 2) * _Point;
   double distance = MathMax(atr * InpInitialStopAtr, minDistance);
   double sl = NormalizeDouble(tick.ask - distance, _Digits);

   bool sent = g_trade.Buy(volume, _Symbol, 0.0, sl, 0.0, "GoldPilot BUY");
   PrintFormat("GoldPilot BUY request=%s retcode=%u %s", sent ? "true" : "false",
               g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription());
   return sent && (g_trade.ResultRetcode() == TRADE_RETCODE_DONE ||
                   g_trade.ResultRetcode() == TRADE_RETCODE_PLACED);
}

bool OpenSell(double atr)
{
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return false;
   double volume = NormalizeVolume(InpFixedLots);
   if(volume <= 0) return false;

   int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDistance = (stopsLevel + 2) * _Point;
   double distance = MathMax(atr * InpInitialStopAtr, minDistance);
   double sl = NormalizeDouble(tick.bid + distance, _Digits);

   bool sent = g_trade.Sell(volume, _Symbol, 0.0, sl, 0.0, "GoldPilot SELL");
   PrintFormat("GoldPilot SELL request=%s retcode=%u %s", sent ? "true" : "false",
               g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription());
   return sent && (g_trade.ResultRetcode() == TRADE_RETCODE_DONE ||
                   g_trade.ResultRetcode() == TRADE_RETCODE_PLACED);
}

void ManageTrailingStops()
{
   double atr;
   if(!ReadBufferValue(g_atrHandle, 0, atr) || atr <= 0.0) return;

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;

   int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   int freezeLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double minDistance = (MathMax(stopsLevel, freezeLevel) + 2) * _Point;

   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol ||
         PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL = PositionGetDouble(POSITION_SL);
      double currentTP = PositionGetDouble(POSITION_TP);
      double profitPoints = (type == POSITION_TYPE_BUY)
                            ? (tick.bid - entry) / _Point
                            : (entry - tick.ask) / _Point;

      double candidate = currentSL;
      if(profitPoints >= InpBreakEvenTriggerPoints)
      {
         double be = (type == POSITION_TYPE_BUY)
                     ? entry + InpBreakEvenOffsetPoints * _Point
                     : entry - InpBreakEvenOffsetPoints * _Point;
         if(type == POSITION_TYPE_BUY && (candidate == 0 || be > candidate)) candidate = be;
         if(type == POSITION_TYPE_SELL && (candidate == 0 || be < candidate)) candidate = be;
      }

      double atrTrail = (type == POSITION_TYPE_BUY)
                        ? tick.bid - atr * InpAtrTrailMultiplier
                        : tick.ask + atr * InpAtrTrailMultiplier;
      if(type == POSITION_TYPE_BUY && (candidate == 0 || atrTrail > candidate)) candidate = atrTrail;
      if(type == POSITION_TYPE_SELL && (candidate == 0 || atrTrail < candidate)) candidate = atrTrail;

      candidate = NormalizeDouble(candidate, _Digits);
      if(type == POSITION_TYPE_BUY)
      {
         if(candidate <= 0 || candidate >= tick.bid - minDistance) continue;
         if(currentSL > 0 && candidate - currentSL < InpTrailStepPoints * _Point) continue;
         if(currentSL > 0 && candidate <= currentSL) continue;
      }
      else
      {
         if(candidate <= tick.ask + minDistance) continue;
         if(currentSL > 0 && currentSL - candidate < InpTrailStepPoints * _Point) continue;
         if(currentSL > 0 && candidate >= currentSL) continue;
      }

      bool modified = g_trade.PositionModify(ticket, candidate, currentTP);
      uint retcode = g_trade.ResultRetcode();
      PrintFormat("GoldPilot trailing ticket=%I64u sl=%.*f request=%s retcode=%u %s",
                  ticket, _Digits, candidate, modified ? "true" : "false",
                  retcode, g_trade.ResultRetcodeDescription());
   }
}

void SendHeartbeat()
{
   bool secureRemote = (StringFind(InpApiBaseUrl, "https://") == 0);
   bool localLoopback = (StringFind(InpApiBaseUrl, "http://127.0.0.1:") == 0 ||
                         StringFind(InpApiBaseUrl, "http://localhost:") == 0);
   if(!InpEnableTelemetry || InpAgentToken == "" || (!secureRemote && !localLoopback)) return;

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;

   string marginMode = g_isHedging ? "hedging" : "netting";
   string body = StringFormat(
      "{\"agentId\":\"%s\",\"terminal\":\"MetaTrader 5\",\"accountLogin\":\"masked\",\"symbol\":\"%s\",\"timeframe\":\"%s\",\"tradingEnabled\":%s,\"bid\":%.5f,\"ask\":%.5f,\"spreadPoints\":%.1f,\"marginMode\":\"%s\",\"positions\":%d,\"timestamp\":\"%s\"}",
      InpAgentId, _Symbol, EnumToString(InpSignalTimeframe),
      InpEnableTrading ? "true" : "false", tick.bid, tick.ask,
      (tick.ask - tick.bid) / _Point, marginMode, CountOwnedPositions(),
      TimeToString(TimeGMT(), TIME_DATE|TIME_SECONDS));

   char data[];
   char response[];
   string responseHeaders;
   StringToCharArray(body, data, 0, WHOLE_ARRAY, CP_UTF8);
   if(ArraySize(data) > 0) ArrayResize(data, ArraySize(data) - 1);

   string headers = "Content-Type: application/json\r\nAuthorization: Bearer " +
                    InpAgentToken + "\r\n";
   int status = WebRequest("POST", InpApiBaseUrl + "/api/agent/heartbeat",
                           headers, 3000, data, response, responseHeaders);
   if(status != 200)
      PrintFormat("GoldPilot heartbeat failed: HTTP=%d error=%d", status, GetLastError());
}

void UpdateChartComment()
{
   string mode = InpEnableTrading ? "ARMED (local input)" : "SAFE / ENTRIES DISABLED";
   Comment("GoldPilot v0.1.0\n",
           "Symbol: ", _Symbol, "\n",
           "Mode: ", mode, "\n",
           "Owned positions: ", CountOwnedPositions(), "\n",
           "Margin mode: ", g_isHedging ? "HEDGING" : "NETTING", "\n",
           "Magic: ", InpMagicNumber, "\n",
           "API telemetry: ", InpEnableTelemetry ? "configured" : "off");
}

int OnInit()
{
   if(!IsGoldSymbol())
   {
      Print("GoldPilot must be attached to an XAUUSD/GOLD symbol chart.");
      return INIT_FAILED;
   }

   g_isHedging = (AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpMaxDeviationPoints);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_fastEmaHandle = iMA(_Symbol, InpSignalTimeframe, InpFastEma, 0, MODE_EMA, PRICE_CLOSE);
   g_slowEmaHandle = iMA(_Symbol, InpSignalTimeframe, InpSlowEma, 0, MODE_EMA, PRICE_CLOSE);
   g_rsiHandle = iRSI(_Symbol, InpSignalTimeframe, InpRsiPeriod, PRICE_CLOSE);
   g_atrHandle = iATR(_Symbol, InpSignalTimeframe, InpAtrPeriod);

   if(g_fastEmaHandle == INVALID_HANDLE || g_slowEmaHandle == INVALID_HANDLE ||
      g_rsiHandle == INVALID_HANDLE || g_atrHandle == INVALID_HANDLE)
   {
      Print("GoldPilot failed to initialize indicator handles.");
      return INIT_FAILED;
   }

   MqlDateTime now;
   TimeToStruct(TimeCurrent(), now);
   g_dayOfYear = now.day_of_year;
   g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);

   EventSetTimer(MathMax(5, InpHeartbeatSeconds));
   PrintFormat("GoldPilot initialized. Magic=%I64d hedging=%s tradingEnabled=%s",
               InpMagicNumber, g_isHedging ? "yes" : "no",
               InpEnableTrading ? "yes" : "no");
   UpdateChartComment();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(g_fastEmaHandle != INVALID_HANDLE) IndicatorRelease(g_fastEmaHandle);
   if(g_slowEmaHandle != INVALID_HANDLE) IndicatorRelease(g_slowEmaHandle);
   if(g_rsiHandle != INVALID_HANDLE) IndicatorRelease(g_rsiHandle);
   if(g_atrHandle != INVALID_HANDLE) IndicatorRelease(g_atrHandle);
   Comment("");
}

void OnTimer()
{
   SendHeartbeat();
   UpdateChartComment();
}

void OnTick()
{
   // Local protection always runs, even when trading is disabled or API is offline.
   ManageTrailingStops();

   if(!IsNewSignalBar() || !EntryGuardsPass()) return;

   SignalResult signal = EvaluateSignal();
   double atr;
   if(!ReadBufferValue(g_atrHandle, 1, atr) || atr <= 0.0) return;

   PrintFormat("GoldPilot signal BUY=%d [%s] SELL=%d [%s]",
               signal.buyScore, signal.buyReason,
               signal.sellScore, signal.sellReason);

   // One new entry per signal bar. Ambiguous simultaneous scores are ignored.
   if(signal.buyScore >= InpMinimumSignalScore &&
      signal.buyScore > signal.sellScore)
      OpenBuy(atr);
   else if(signal.sellScore >= InpMinimumSignalScore &&
           signal.sellScore > signal.buyScore)
      OpenSell(atr);
}
