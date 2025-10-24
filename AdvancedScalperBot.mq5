
//+------------------------------------------------------------------+
//|                                        AdvancedScalperBot.mq5    |
//|                   Продвинутый скальпер с минимальной прибылью    |
//|                        Постоянная торговля для заработка         |
//+------------------------------------------------------------------+
#property copyright "Advanced Scalper 2024"
#property version   "1.00"
#property description "Мультивалютный скальпер с быстрым заработком"

//--- ВХОДНЫЕ ПАРАМЕТРЫ
input group "========== ТОРГУЕМЫЕ ПАРЫ =========="
input string   TradingSymbols = "EURUSD,GBPUSD";         // Список пар через запятую
input double   LotPerSymbol = 0.01;                      // Размер лота на пару
input int      MaxPositionsPerSymbol = 1;                // Макс позиций на пару
input int      MaxTotalPositions = 2;                    // Макс позиций всего

input group "========== СКАЛЬПИНГ СТРАТЕГИЯ =========="
input int      MinProfitPips = 10;                       // Мин прибыль (пипсов)
input int      StopLossPips = 20;                        // Стоп-лосс (пипсов)
input int      TakeProfitPips = 30;                      // Тейк-профит (пипсов)
input int      TrailingStopPips = 5;                     // Трейлинг стоп (0=выкл)
input bool     CloseAtMinProfit = true;                  // Закрывать при мин прибыли
input int      MaxSpreadPips = 3;                        // Макс спред для входа

input group "========== ИНДИКАТОРЫ =========="
input int      EMA_Fast = 5;                             // Быстрая EMA
input int      EMA_Slow = 13;                            // Медленная EMA
input int      RSI_Period = 14;                          // Период RSI
input int      RSI_Overbought = 70;                      // Перекупленность
input int      RSI_Oversold = 30;                        // Перепроданность

input group "========== АГРЕССИВНОСТЬ =========="
input bool     AggressiveMode = true;                    // Агрессивный режим
input int      MinBarsSinceLastTrade = 3;                // Мин баров между сделками
input bool     AllowMultipleDirections = true;           // Разные направления на парах

input group "========== УПРАВЛЕНИЕ РИСКАМИ =========="
input double   MaxDailyLossUSD = 20.0;                   // Макс дневной убыток
input double   DailyProfitTargetUSD = 15.0;              // Дневная цель
input bool     StopAtDailyTarget = false;                // Остановить при цели
input int      MaxConsecutiveLosses = 3;                 // Макс подряд убытков
input bool     PauseAfterMaxLosses = true;               // Пауза после убытков
input int      PauseMinutes = 30;                        // Минут паузы
input int      MagicNumber = 88888;                      // Magic Number

//--- Структура для хранения информации о символах
struct SymbolData
{
   string   symbol;
   int      handleEMAFast;
   int      handleEMASlow;
   int      handleRSI;
   datetime lastTradeTime;
   int      consecutiveLosses;
};

SymbolData symbolsArray[];
int totalSymbols = 0;

double dailyProfit = 0.0;
double dailyLoss = 0.0;
datetime lastDayReset;
bool tradingEnabled = true;
datetime pauseUntil = 0;
int consecutiveLossCount = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("================================================");
   Print("🚀 Запуск Advanced Scalper Bot v1.0");
   Print("================================================");

   //--- Парсинг символов
   string symbolsList = TradingSymbols;
   string tempSymbols[];
   int count = StringSplit(symbolsList, ',', tempSymbols);

   ArrayResize(symbolsArray, count);
   totalSymbols = 0;

   for(int i = 0; i < count; i++)
   {
      string sym = tempSymbols[i];
      StringTrimLeft(sym);
      StringTrimRight(sym);

      if(StringLen(sym) > 0)
      {
         //--- Добавление в Market Watch
         SymbolSelect(sym, true);

         symbolsArray[totalSymbols].symbol = sym;
         symbolsArray[totalSymbols].lastTradeTime = 0;
         symbolsArray[totalSymbols].consecutiveLosses = 0;

         //--- Инициализация индикаторов
         if(InitIndicators(totalSymbols))
         {
            Print("✓ Инициализирован: ", sym);
            totalSymbols++;
         }
         else
         {
            Print("✗ Ошибка инициализации: ", sym);
         }
      }
   }

   if(totalSymbols == 0)
   {
      Print("❌ ОШИБКА: Не удалось инициализировать ни одного символа!");
      return INIT_FAILED;
   }

   ArrayResize(symbolsArray, totalSymbols);

   lastDayReset = TimeCurrent();
   dailyProfit = 0.0;
   dailyLoss = 0.0;

   Print("✓ Всего символов: ", totalSymbols);
   Print("✓ Режим: ", (AggressiveMode ? "Агрессивный 🔥" : "Консервативный 🛡️"));
   Print("✓ Мин прибыль: ", MinProfitPips, " пипсов");
   Print("✓ Risk: SL=", StopLossPips, " / TP=", TakeProfitPips);
   Print("================================================");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Print("================================================");
   Print("Остановка Advanced Scalper Bot");
   Print("Дневная прибыль: $", DoubleToString(dailyProfit, 2));
   Print("Дневной убыток: $", DoubleToString(dailyLoss, 2));
   Print("Чистая прибыль: $", DoubleToString(dailyProfit - dailyLoss, 2));
   Print("================================================");

   //--- Освобождение индикаторов
   for(int i = 0; i < totalSymbols; i++)
   {
      if(symbolsArray[i].handleEMAFast != INVALID_HANDLE)
         IndicatorRelease(symbolsArray[i].handleEMAFast);
      if(symbolsArray[i].handleEMASlow != INVALID_HANDLE)
         IndicatorRelease(symbolsArray[i].handleEMASlow);
      if(symbolsArray[i].handleRSI != INVALID_HANDLE)
         IndicatorRelease(symbolsArray[i].handleRSI);
   }
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- Проверка дневных лимитов
   CheckDailyLimits();

   if(!tradingEnabled)
      return;

   //--- Проверка паузы
   if(pauseUntil > 0 && TimeCurrent() < pauseUntil)
      return;
   else if(pauseUntil > 0 && TimeCurrent() >= pauseUntil)
   {
      pauseUntil = 0;
      consecutiveLossCount = 0;
      Print("✓ Пауза завершена. Возобновление торговли.");
   }

   //--- Обработка каждого символа
   for(int i = 0; i < totalSymbols; i++)
   {
      string symbol = symbolsArray[i].symbol;

      //--- Управление открытыми позициями
      ManagePositions(i);

      //--- Проверка возможности открытия новой позиции
      if(CanOpenPosition(i))
      {
         //--- Анализ сигналов
         int signal = AnalyzeSignals(i);

         if(signal == 1) // BUY
         {
            OpenPosition(i, ORDER_TYPE_BUY);
         }
         else if(signal == -1) // SELL
         {
            OpenPosition(i, ORDER_TYPE_SELL);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Инициализация индикаторов                                        |
//+------------------------------------------------------------------+
bool InitIndicators(int index)
{
   string symbol = symbolsArray[index].symbol;

   //--- EMA Fast
   symbolsArray[index].handleEMAFast = iMA(symbol, PERIOD_CURRENT, EMA_Fast, 0, MODE_EMA, PRICE_CLOSE);
   if(symbolsArray[index].handleEMAFast == INVALID_HANDLE)
   {
      Print("Ошибка создания EMA Fast для ", symbol);
      return false;
   }

   //--- EMA Slow
   symbolsArray[index].handleEMASlow = iMA(symbol, PERIOD_CURRENT, EMA_Slow, 0, MODE_EMA, PRICE_CLOSE);
   if(symbolsArray[index].handleEMASlow == INVALID_HANDLE)
   {
      Print("Ошибка создания EMA Slow для ", symbol);
      return false;
   }

   //--- RSI
   symbolsArray[index].handleRSI = iRSI(symbol, PERIOD_CURRENT, RSI_Period, PRICE_CLOSE);
   if(symbolsArray[index].handleRSI == INVALID_HANDLE)
   {
      Print("Ошибка создания RSI для ", symbol);
      return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Анализ сигналов для входа                                        |
//+------------------------------------------------------------------+
int AnalyzeSignals(int symbolIndex)
{
   string symbol = symbolsArray[symbolIndex].symbol;

   //--- Получение данных индикаторов
   double emaFast[], emaSlow[], rsi[];
   ArraySetAsSeries(emaFast, true);
   ArraySetAsSeries(emaSlow, true);
   ArraySetAsSeries(rsi, true);

   if(CopyBuffer(symbolsArray[symbolIndex].handleEMAFast, 0, 0, 3, emaFast) < 3)
      return 0;
   if(CopyBuffer(symbolsArray[symbolIndex].handleEMASlow, 0, 0, 3, emaSlow) < 3)
      return 0;
   if(CopyBuffer(symbolsArray[symbolIndex].handleRSI, 0, 0, 3, rsi) < 3)
      return 0;

   //--- Проверка спреда
   double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double pipValue = (digits == 5 || digits == 3) ? point * 10 : point;

   double spreadPips = (ask - bid) / pipValue;
   if(spreadPips > MaxSpreadPips)
      return 0; // Спред слишком большой

   //--- Проверка времени с последней сделки
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   if(CopyRates(symbol, PERIOD_CURRENT, 0, MinBarsSinceLastTrade + 1, rates) < MinBarsSinceLastTrade + 1)
      return 0;

   if(symbolsArray[symbolIndex].lastTradeTime > 0)
   {
      int barsSinceLastTrade = 0;
      for(int i = 0; i < ArraySize(rates); i++)
      {
         if(rates[i].time > symbolsArray[symbolIndex].lastTradeTime)
            barsSinceLastTrade++;
         else
            break;
      }

      if(barsSinceLastTrade < MinBarsSinceLastTrade)
         return 0; // Слишком рано для новой сделки
   }

   //--- Сигналы
   bool buySignal = false;
   bool sellSignal = false;

   if(AggressiveMode)
   {
      // Агрессивный: EMA кроссовер + RSI фильтр
      buySignal = (emaFast[0] > emaSlow[0] &&
                   emaFast[1] <= emaSlow[1] &&
                   rsi[0] < RSI_Overbought &&
                   rsi[0] > RSI_Oversold);

      sellSignal = (emaFast[0] < emaSlow[0] &&
                    emaFast[1] >= emaSlow[1] &&
                    rsi[0] > RSI_Oversold &&
                    rsi[0] < RSI_Overbought);
   }
   else
   {
      // Консервативный: строгие условия
      buySignal = (emaFast[0] > emaSlow[0] &&
                   emaFast[1] <= emaSlow[1] &&
                   rsi[0] < 50 &&
                   rsi[0] > RSI_Oversold + 5);

      sellSignal = (emaFast[0] < emaSlow[0] &&
                    emaFast[1] >= emaSlow[1] &&
                    rsi[0] > 50 &&
                    rsi[0] < RSI_Overbought - 5);
   }

   if(buySignal)
      return 1;
   else if(sellSignal)
      return -1;
   else
      return 0;
}

//+------------------------------------------------------------------+
//| Открытие позиции                                                 |
//+------------------------------------------------------------------+
void OpenPosition(int symbolIndex, ENUM_ORDER_TYPE orderType)
{
   string symbol = symbolsArray[symbolIndex].symbol;

   double price = (orderType == ORDER_TYPE_BUY) ?
                  SymbolInfoDouble(symbol, SYMBOL_ASK) :
                  SymbolInfoDouble(symbol, SYMBOL_BID);

   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double pipValue = (digits == 5 || digits == 3) ? point * 10 : point;

   //--- Расчет SL и TP
   double sl = 0, tp = 0;

   if(orderType == ORDER_TYPE_BUY)
   {
      sl = price - StopLossPips * pipValue;
      tp = price + TakeProfitPips * pipValue;
   }
   else
   {
      sl = price + StopLossPips * pipValue;
      tp = price - TakeProfitPips * pipValue;
   }

   sl = NormalizeDouble(sl, digits);
   tp = NormalizeDouble(tp, digits);

   //--- Подготовка запроса
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = symbol;
   request.volume = LotPerSymbol;
   request.type = orderType;
   request.price = price;
   request.sl = sl;
   request.tp = tp;
   request.deviation = 10;
   request.magic = MagicNumber;
   request.comment = "AdvScalper";
   request.type_filling = ORDER_FILLING_IOC;

   //--- Отправка ордера
   if(OrderSend(request, result))
   {
      if(result.retcode == TRADE_RETCODE_DONE || result.retcode == TRADE_RETCODE_PLACED)
      {
         string direction = (orderType == ORDER_TYPE_BUY) ? "BUY 📈" : "SELL 📉";
         Print("✓ ", direction, " ", symbol, " @ ", DoubleToString(price, digits),
               " | SL:", DoubleToString(sl, digits),
               " | TP:", DoubleToString(tp, digits));

         symbolsArray[symbolIndex].lastTradeTime = TimeCurrent();
      }
      else
      {
         Print("⚠️ Ошибка открытия ", symbol, ": ", result.retcode, " - ", result.comment);
      }
   }
   else
   {
      Print("⚠️ OrderSend failed ", symbol, ": ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Управление открытыми позициями                                   |
//+------------------------------------------------------------------+
void ManagePositions(int symbolIndex)
{
   string symbol = symbolsArray[symbolIndex].symbol;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != symbol)
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      double profit = PositionGetDouble(POSITION_PROFIT);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);

      int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      double pipValue = (digits == 5 || digits == 3) ? point * 10 : point;

      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

      //--- Расчет прибыли в пипсах
      double profitPips = 0;
      if(posType == POSITION_TYPE_BUY)
         profitPips = (currentPrice - openPrice) / pipValue;
      else
         profitPips = (openPrice - currentPrice) / pipValue;

      //--- Закрытие при достижении минимальной прибыли
      if(CloseAtMinProfit && profitPips >= MinProfitPips && profit > 0)
      {
         ClosePosition(ticket, symbol, "MinProfit");
         continue;
      }

      //--- Трейлинг стоп
      if(TrailingStopPips > 0 && profitPips > TrailingStopPips)
      {
         UpdateTrailingStop(ticket, symbol, symbolIndex);
      }
   }
}

//+------------------------------------------------------------------+
//| Обновление трейлинг стопа                                        |
//+------------------------------------------------------------------+
void UpdateTrailingStop(ulong ticket, string symbol, int symbolIndex)
{
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double pipValue = (digits == 5 || digits == 3) ? point * 10 : point;

   double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
   double currentSL = PositionGetDouble(POSITION_SL);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);

   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

   double newSL = 0;
   bool needUpdate = false;

   if(posType == POSITION_TYPE_BUY)
   {
      newSL = currentPrice - TrailingStopPips * pipValue;
      if(newSL > currentSL && newSL > openPrice)
         needUpdate = true;
   }
   else
   {
      newSL = currentPrice + TrailingStopPips * pipValue;
      if((currentSL == 0 || newSL < currentSL) && newSL < openPrice)
         needUpdate = true;
   }

   if(needUpdate)
   {
      newSL = NormalizeDouble(newSL, digits);

      MqlTradeRequest request = {};
      MqlTradeResult result = {};

      request.action = TRADE_ACTION_SLTP;
      request.position = ticket;
      request.symbol = symbol;
      request.sl = newSL;
      request.tp = PositionGetDouble(POSITION_TP);

      if(OrderSend(request, result))
      {
         if(result.retcode == TRADE_RETCODE_DONE)
         {
            Print("✓ Трейлинг: ", symbol, " SL → ", DoubleToString(newSL, digits));
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Закрытие позиции                                                 |
//+------------------------------------------------------------------+
void ClosePosition(ulong ticket, string symbol, string reason)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   double profit = PositionGetDouble(POSITION_PROFIT);

   request.action = TRADE_ACTION_DEAL;
   request.position = ticket;
   request.symbol = symbol;
   request.volume = PositionGetDouble(POSITION_VOLUME);
   request.type = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   request.price = (request.type == ORDER_TYPE_SELL) ?
                   SymbolInfoDouble(symbol, SYMBOL_BID) :
                   SymbolInfoDouble(symbol, SYMBOL_ASK);
   request.deviation = 10;
   request.magic = MagicNumber;

   if(OrderSend(request, result))
   {
      if(result.retcode == TRADE_RETCODE_DONE)
      {
         string emoji = (profit > 0) ? "💰" : "❌";
         Print(emoji, " Закрыта ", symbol, " (", reason, ") | P/L: $", DoubleToString(profit, 2));

         if(profit > 0)
         {
            dailyProfit += profit;
            consecutiveLossCount = 0; // Сброс счетчика
         }
         else
         {
            dailyLoss += MathAbs(profit);
            consecutiveLossCount++;

            // Проверка паузы после убытков
            if(PauseAfterMaxLosses && consecutiveLossCount >= MaxConsecutiveLosses)
            {
               pauseUntil = TimeCurrent() + PauseMinutes * 60;
               Print("⚠️ ", MaxConsecutiveLosses, " убытка подряд. Пауза на ", PauseMinutes, " мин.");
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Проверка возможности открытия позиции                            |
//+------------------------------------------------------------------+
bool CanOpenPosition(int symbolIndex)
{
   string symbol = symbolsArray[symbolIndex].symbol;

   //--- Подсчет позиций
   int positionsForSymbol = 0;
   int totalPositions = 0;

   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0)
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      totalPositions++;

      if(PositionGetString(POSITION_SYMBOL) == symbol)
         positionsForSymbol++;
   }

   if(positionsForSymbol >= MaxPositionsPerSymbol)
      return false;

   if(totalPositions >= MaxTotalPositions)
      return false;

   return true;
}

//+------------------------------------------------------------------+
//| Проверка дневных лимитов                                         |
//+------------------------------------------------------------------+
void CheckDailyLimits()
{
   MqlDateTime dtNow, dtLast;
   TimeToStruct(TimeCurrent(), dtNow);
   TimeToStruct(lastDayReset, dtLast);

   //--- Новый день - сброс счетчиков
   if(dtNow.day != dtLast.day)
   {
      Print("📊 Дневная статистика за ", TimeToString(lastDayReset, TIME_DATE), ":");
      Print("   Прибыль: $", DoubleToString(dailyProfit, 2));
      Print("   Убыток: $", DoubleToString(dailyLoss, 2));
      Print("   Чистая: $", DoubleToString(dailyProfit - dailyLoss, 2));

      dailyProfit = 0.0;
      dailyLoss = 0.0;
      lastDayReset = TimeCurrent();
      tradingEnabled = true;
   }

   //--- Проверка лимита убытков
   if(dailyLoss >= MaxDailyLossUSD)
   {
      if(tradingEnabled)
      {
         Print("⛔ СТОП! Дневной лимит убытков достигнут: $", DoubleToString(dailyLoss, 2));
         CloseAllPositions("DailyLossLimit");
         tradingEnabled = false;
      }
   }

   //--- Проверка цели прибыли
   if(StopAtDailyTarget && dailyProfit >= DailyProfitTargetUSD)
   {
      if(tradingEnabled)
      {
         Print("🎯 Дневная цель достигнута: $", DoubleToString(dailyProfit, 2));
         CloseAllPositions("DailyTarget");
         tradingEnabled = false;
      }
   }
}

//+------------------------------------------------------------------+
//| Закрытие всех позиций                                            |
//+------------------------------------------------------------------+
void CloseAllPositions(string reason)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0)
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      string symbol = PositionGetString(POSITION_SYMBOL);
      ClosePosition(ticket, symbol, reason);
   }
}
//+------------------------------------------------------------------+
