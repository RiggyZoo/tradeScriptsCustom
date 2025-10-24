//+------------------------------------------------------------------+
//|                                                   TradingBot.mq5 |
//|                        Торговый робот на основе индикаторов      |
//|                   MA + RSI + MACD стратегия + Фильтр новостей   |
//+------------------------------------------------------------------+
#property copyright "Trading Bot"
#property version   "2.00"
#property strict

//--- Входные параметры
input double   Lot = 0.1;                    // Размер лота
input int      StopLoss = 100;               // Stop Loss в пунктах
input int      TakeProfit = 200;             // Take Profit в пунктах
input int      MagicNumber = 12345;          // Магический номер для идентификации ордеров

//--- Параметры индикаторов
input int      MA_Period = 50;               // Период скользящей средней
input int      RSI_Period = 14;              // Период RSI
input int      RSI_Overbought = 70;          // Уровень перекупленности RSI
input int      RSI_Oversold = 30;            // Уровень перепроданности RSI
input int      MACD_Fast = 12;               // Быстрая EMA для MACD
input int      MACD_Slow = 26;               // Медленная EMA для MACD
input int      MACD_Signal = 9;              // Сигнальная линия MACD

//--- Параметры фильтра новостей
input bool     UseNewsFilter = true;         // Использовать фильтр новостей
input int      MinutesBeforeNews = 30;       // Минут до новости не торговать
input int      MinutesAfterNews = 30;        // Минут после новости не торговать
input ENUM_CALENDAR_EVENT_IMPORTANCE NewsImportance = CALENDAR_IMPORTANCE_HIGH;  // Минимальная важность новостей

//--- Глобальные переменные
int maHandle;        // Хэндл индикатора Moving Average
int rsiHandle;       // Хэндл индикатора RSI
int macdHandle;      // Хэндл индикатора MACD

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Инициализация индикаторов
   maHandle = iMA(_Symbol, PERIOD_CURRENT, MA_Period, 0, MODE_SMA, PRICE_CLOSE);
   rsiHandle = iRSI(_Symbol, PERIOD_CURRENT, RSI_Period, PRICE_CLOSE);
   macdHandle = iMACD(_Symbol, PERIOD_CURRENT, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE);

   //--- Проверка инициализации индикаторов
   if(maHandle == INVALID_HANDLE || rsiHandle == INVALID_HANDLE || macdHandle == INVALID_HANDLE)
   {
      Print("Ошибка инициализации индикаторов!");
      return(INIT_FAILED);
   }

   Print("Торговый робот успешно запущен!");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //--- Освобождение хэндлов индикаторов
   IndicatorRelease(maHandle);
   IndicatorRelease(rsiHandle);
   IndicatorRelease(macdHandle);

   Print("Торговый робот остановлен");
}

//+------------------------------------------------------------------+
//| Проверка наличия важных новостей в ближайшее время               |
//+------------------------------------------------------------------+
bool IsNewsTime()
{
   if(!UseNewsFilter)
      return false;  // Фильтр новостей отключен

   MqlCalendarValue values[];
   datetime time_from = TimeCurrent() - MinutesBeforeNews * 60;
   datetime time_to = TimeCurrent() + MinutesAfterNews * 60;

   // Получаем события календаря
   if(CalendarValueHistory(values, time_from, time_to))
   {
      for(int i = 0; i < ArraySize(values); i++)
      {
         MqlCalendarEvent event;
         MqlCalendarCountry country;

         // Получаем информацию о событии
         if(CalendarEventById(values[i].event_id, event))
         {
            // Проверяем важность события
            if(event.importance >= NewsImportance)
            {
               // Получаем информацию о стране
               if(CalendarCountryById(event.country_id, country))
               {
                  // Проверяем валюту - должна быть связана с текущим символом
                  string symbol_base = SymbolInfoString(_Symbol, SYMBOL_CURRENCY_BASE);
                  string symbol_profit = SymbolInfoString(_Symbol, SYMBOL_CURRENCY_PROFIT);

                  if(country.currency == symbol_base || country.currency == symbol_profit)
                  {
                     Print("Обнаружена важная новость: ", event.name, " в ", TimeToString(values[i].time),
                           " (", country.currency, "). Торговля приостановлена.");
                     return true;
                  }
               }
            }
         }
      }
   }

   return false;  // Важных новостей не обнаружено
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- Проверка наличия важных новостей
   if(IsNewsTime())
      return;  // Не торгуем во время новостей

   //--- Проверяем, есть ли уже открытые позиции
   if(PositionsTotal() > 0)
      return;  // Если позиция открыта, не открываем новую

   //--- Получение данных индикаторов
   double ma[], rsi[], macdMain[], macdSignal[];

   ArraySetAsSeries(ma, true);
   ArraySetAsSeries(rsi, true);
   ArraySetAsSeries(macdMain, true);
   ArraySetAsSeries(macdSignal, true);

   //--- Копирование данных индикаторов
   if(CopyBuffer(maHandle, 0, 0, 3, ma) <= 0) return;
   if(CopyBuffer(rsiHandle, 0, 0, 3, rsi) <= 0) return;
   if(CopyBuffer(macdHandle, 0, 0, 3, macdMain) <= 0) return;
   if(CopyBuffer(macdHandle, 1, 0, 3, macdSignal) <= 0) return;

   //--- Получение текущей цены
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   //--- Проверка условий для покупки (BUY)
   if(CheckBuySignal(ma, rsi, macdMain, macdSignal, ask))
   {
      OpenBuy(ask);
   }

   //--- Проверка условий для продажи (SELL)
   if(CheckSellSignal(ma, rsi, macdMain, macdSignal, bid))
   {
      OpenSell(bid);
   }
}

//+------------------------------------------------------------------+
//| Проверка сигнала на покупку                                      |
//+------------------------------------------------------------------+
bool CheckBuySignal(double &ma[], double &rsi[], double &macdMain[], double &macdSignal[], double price)
{
   //--- Условия для покупки:
   // 1. Цена выше скользящей средней (восходящий тренд)
   // 2. RSI ниже уровня перекупленности и растет
   // 3. MACD пересекает сигнальную линию снизу вверх

   if(price > ma[0] &&                              // Цена выше MA
      rsi[0] < RSI_Overbought &&                    // RSI не перекуплен
      rsi[0] > rsi[1] &&                            // RSI растет
      macdMain[0] > macdSignal[0] &&                // MACD выше сигнальной линии
      macdMain[1] <= macdSignal[1])                 // Было пересечение
   {
      return true;
   }

   return false;
}

//+------------------------------------------------------------------+
//| Проверка сигнала на продажу                                      |
//+------------------------------------------------------------------+
bool CheckSellSignal(double &ma[], double &rsi[], double &macdMain[], double &macdSignal[], double price)
{
   //--- Условия для продажи:
   // 1. Цена ниже скользящей средней (нисходящий тренд)
   // 2. RSI выше уровня перепроданности и падает
   // 3. MACD пересекает сигнальную линию сверху вниз

   if(price < ma[0] &&                              // Цена ниже MA
      rsi[0] > RSI_Oversold &&                      // RSI не перепродан
      rsi[0] < rsi[1] &&                            // RSI падает
      macdMain[0] < macdSignal[0] &&                // MACD ниже сигнальной линии
      macdMain[1] >= macdSignal[1])                 // Было пересечение
   {
      return true;
   }

   return false;
}

//+------------------------------------------------------------------+
//| Открытие позиции на покупку                                      |
//+------------------------------------------------------------------+
void OpenBuy(double price)
{
   double sl = price - StopLoss * _Point;
   double tp = price + TakeProfit * _Point;

   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = Lot;
   request.type = ORDER_TYPE_BUY;
   request.price = price;
   request.sl = sl;
   request.tp = tp;
   request.deviation = 10;
   request.magic = MagicNumber;
   request.comment = "Buy Signal";

   if(OrderSend(request, result))
   {
      Print("Открыта позиция BUY. Тикет: ", result.order, " Цена: ", price);
   }
   else
   {
      Print("Ошибка открытия BUY: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Открытие позиции на продажу                                      |
//+------------------------------------------------------------------+
void OpenSell(double price)
{
   double sl = price + StopLoss * _Point;
   double tp = price - TakeProfit * _Point;

   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = Lot;
   request.type = ORDER_TYPE_SELL;
   request.price = price;
   request.sl = sl;
   request.tp = tp;
   request.deviation = 10;
   request.magic = MagicNumber;
   request.comment = "Sell Signal";

   if(OrderSend(request, result))
   {
      Print("Открыта позиция SELL. Тикет: ", result.order, " Цена: ", price);
   }
   else
   {
      Print("Ошибка открытия SELL: ", GetLastError());
   }
}
//+------------------------------------------------------------------+
