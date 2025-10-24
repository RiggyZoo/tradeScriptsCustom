//+------------------------------------------------------------------+
//|                              MetalsAutoTrader.mq5                |
//|   Автотрейдинг металлов: XAUUSD, XAGUSD, XPTUSD, XPDUSD          |
//|   Вход: кросс EMA + фильтр RSI; SL/TP/Трейлинг по ATR            |
//|   Money-менеджмент: объём от % риска                             |
//+------------------------------------------------------------------+
#property strict
#property version   "1.00"
#property description "Металлы (XAU/XAG/XPT/XPD). EMA кросс + RSI фильтр, SL/TP/ТС по ATR, автозакрытие."

#include <Trade/Trade.mqh>

//============================ ПАРАМЕТРЫ ============================
input string   SymbolsCSV         = "XAUUSD,XAGUSD"; // список металлов через запятую
input ENUM_TIMEFRAMES Timeframe   = PERIOD_H1;

input int      EMA_Fast           = 50;
input int      EMA_Slow           = 200;
input int      RSI_Period         = 14;
input int      RSI_BuyMin         = 45;              // фильтр на перепроданность/нейтраль
input int      RSI_SellMax        = 55;              // фильтр на перекупленность/нейтраль

input int      ATR_Period         = 14;
input double   SL_ATR_Mult        = 2.0;             // множитель SL от ATR
input double   TP_ATR_Mult        = 3.0;             // множитель TP от ATR
input double   Trail_ATR_Mult     = 1.0;             // трейлинг-стоп от ATR (0 = выкл.)

input double   RiskPercent        = 1.0;             // риск на сделку (% от баланса)
input int      MagicNumber        = 777001;
input double   MaxSpreadPoints    = 500;             // максимум спреда в пунктах (points)
input bool     CloseOnOpposite    = true;            // закрывать по обратному сигналу

//========================= ГЛОБАЛЬНОЕ =============================
struct SSymbol
{
   string name;
   int    emaFast;
   int    emaSlow;
   int    rsi;
   int    atr;
};
SSymbol syms[];
int     nSyms = 0;

CTrade  trade;

//========================= ХЕЛПЕРЫ ================================
bool ParseSymbols(const string csv)
{
   string s = csv; StringTrimLeft(s); StringTrimRight(s);
   if(StringLen(s)==0) return false;

   int cnt=1; for(int i=0;i<StringLen(s);i++) if(StringGetCharacter(s,i)==',') cnt++;
   ArrayResize(syms, cnt);
   int pos=0,last=0; nSyms=0;
   while(pos!=-1)
   {
      pos = StringFind(s, ",", last);
      string one = (pos==-1)? StringSubstr(s,last) : StringSubstr(s,last,pos-last);
      StringTrimLeft(one); StringTrimRight(one);
      if(StringLen(one)>0)
      {
         syms[nSyms].name = one;
         nSyms++;
         SymbolSelect(one,true);
      }
      last = pos+1;
   }
   return nSyms>0;
}

double GetSpreadPoints(const string sym)
{
   double ask=0,bid=0;
   MqlTick t; if(SymbolInfoTick(sym,t)){ ask=t.ask; bid=t.bid; }
   double point = SymbolInfoDouble(sym,SYMBOL_POINT);
   if(point<=0 || ask<=0 || bid<=0) return 1e9;
   return (ask-bid)/point;
}

bool HasOurPosition(const string sym, long &ptype, double &open_price, double &sl, double &tp, double &vol)
{
   if(!PositionSelect(sym)) return false;
   if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) return false;
   ptype      = PositionGetInteger(POSITION_TYPE);
   open_price = PositionGetDouble(POSITION_PRICE_OPEN);
   sl         = PositionGetDouble(POSITION_SL);
   tp         = PositionGetDouble(POSITION_TP);
   vol        = PositionGetDouble(POSITION_VOLUME);
   return true;
}

double PipToPointFactor(const string sym)
{
   int digits = (int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
   return (digits==3 || digits==5) ? 10.0 : 1.0;
}

// расчёт объёма от риска
double CalcRiskVolume(const string sym, double stop_distance_price)
{
   if(stop_distance_price<=0.0) return 0.0;

   double bal       = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskMoney = bal * MathMax(RiskPercent,0.01) / 100.0;

   double tick_val  = SymbolInfoDouble(sym,SYMBOL_TRADE_TICK_VALUE);
   double tick_size = SymbolInfoDouble(sym,SYMBOL_TRADE_TICK_SIZE);
   if(tick_val<=0 || tick_size<=0) return 0.0;

   double ticks = stop_distance_price / tick_size;
   if(ticks<=0) return 0.0;

   double vol = riskMoney / (ticks * tick_val);

   // нормализация под шаг/лимиты брокера
   double minV=SymbolInfoDouble(sym,SYMBOL_VOLUME_MIN);
   double maxV=SymbolInfoDouble(sym,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(sym,SYMBOL_VOLUME_STEP);
   if(step<=0) step=0.01;
   vol = MathMax(minV, MathMin(maxV, MathFloor(vol/step)*step));
   return vol;
}

// модификация SL/TP у открытой позиции
bool ModifyPositionSLTP(const string sym, double sl, double tp)
{
   MqlTradeRequest r={}; MqlTradeResult res={};
   r.action   = TRADE_ACTION_SLTP;
   r.symbol   = sym;
   r.sl       = sl;
   r.tp       = tp;
   r.magic    = MagicNumber;
   r.deviation= 20;
   return OrderSend(r,res);
}

//========================= СИГНАЛЫ ================================
bool ReadBuffers(int handle, double &b0, double &b1)
{
   double buff[]; ArraySetAsSeries(buff,true);
   if(CopyBuffer(handle,0,0,2,buff)!=2) return false;
   b0 = buff[0]; b1 = buff[1];
   return (b0!=EMPTY_VALUE && b1!=EMPTY_VALUE);
}

enum Dir {NONE=0, LONG=1, SHORT=-1};

Dir GetSignal(const string sym, const SSymbol &sd)
{
   double f0,f1,s0,s1,r0,r1;
   if(!ReadBuffers(sd.emaFast,f0,f1)) return NONE;
   if(!ReadBuffers(sd.emaSlow,s0,s1)) return NONE;
   if(!ReadBuffers(sd.rsi,   r0,r1))  return NONE;

   bool crossUp   = (f1<=s1 && f0>s0);
   bool crossDown = (f1>=s1 && f0<s0);

   if(crossUp   && r0>=RSI_BuyMin)  return LONG;
   if(crossDown && r0<=RSI_SellMax) return SHORT;
   return NONE;
}

//========================= ЖИЗНЕННЫЙ ЦИКЛ ==========================
int OnInit()
{
   if(!ParseSymbols(SymbolsCSV))
   {
      Print("Нет символов для торговли.");
      return INIT_FAILED;
   }

   trade.SetExpertMagicNumber(MagicNumber);

   // создать индикаторы
   for(int i=0;i<nSyms;i++)
   {
      string s = syms[i].name;
      syms[i].emaFast = iMA(s, Timeframe, EMA_Fast, 0, MODE_EMA, PRICE_CLOSE);
      syms[i].emaSlow = iMA(s, Timeframe, EMA_Slow, 0, MODE_EMA, PRICE_CLOSE);
      syms[i].rsi     = iRSI(s, Timeframe, RSI_Period, PRICE_CLOSE);
      syms[i].atr     = iATR(s, Timeframe, ATR_Period);

      if(syms[i].emaFast==INVALID_HANDLE || syms[i].emaSlow==INVALID_HANDLE ||
         syms[i].rsi==INVALID_HANDLE     || syms[i].atr==INVALID_HANDLE)
      {
         Print("Ошибка инициализации индикаторов для ", s);
         return INIT_FAILED;
      }
      Print("Инициализировано: ", s);
   }
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   for(int i=0;i<nSyms;i++)
   {
      IndicatorRelease(syms[i].emaFast);
      IndicatorRelease(syms[i].emaSlow);
      IndicatorRelease(syms[i].rsi);
      IndicatorRelease(syms[i].atr);
   }
   Print("Советник остановлен. Причина: ", reason);
}

bool ReadATR(const int handle, double &atr)
{
   double a[]; ArraySetAsSeries(a,true);
   if(CopyBuffer(handle,0,0,1,a)!=1) return false;
   atr=a[0]; return (atr>0);
}

void ManageTrailing(const string sym, long ptype, double atr, double open_price, double &sl, double tp)
{
   if(Trail_ATR_Mult<=0) return;

   double point = SymbolInfoDouble(sym,SYMBOL_POINT);
   double ask   = SymbolInfoDouble(sym,SYMBOL_ASK);
   double bid   = SymbolInfoDouble(sym,SYMBOL_BID);
   if(point<=0 || ask<=0 || bid<=0) return;

   double trail = atr*Trail_ATR_Mult;
   int    digits = (int)SymbolInfoInteger(sym,SYMBOL_DIGITS);

   if(ptype==POSITION_TYPE_BUY)
   {
      double newSL = MathMax(sl, NormalizeDouble(bid - trail, digits));
      if(newSL > sl && newSL < bid) // подтягиваем, но не за цену
      {
         sl = newSL;
         ModifyPositionSLTP(sym, sl, tp);
      }
   }
   else if(ptype==POSITION_TYPE_SELL)
   {
      double newSL = MathMin(sl, NormalizeDouble(ask + trail, digits));
      if(newSL < sl && newSL > ask) // подтягиваем, но не за цену
      {
         sl = newSL;
         ModifyPositionSLTP(sym, sl, tp);
      }
   }
}

void OnTick()
{
   for(int i=0;i<nSyms;i++)
   {
      string sym = syms[i].name;

      // фильтр по спреду
      if(GetSpreadPoints(sym) > MaxSpreadPoints)
         continue;

      // читаем ATR
      double atr=0;
      if(!ReadATR(syms[i].atr, atr)) continue;

      // позиция?
      long ptype=0; double op=0, sl=0, tp=0, vol=0;
      bool hasPos = HasOurPosition(sym, ptype, op, sl, tp, vol);

      // сигнал
      Dir sig = GetSignal(sym, syms[i]);

      double point   = SymbolInfoDouble(sym,SYMBOL_POINT);
      double factor  = PipToPointFactor(sym);
      int    digits  = (int)SymbolInfoInteger(sym,SYMBOL_DIGITS);

      double ask = SymbolInfoDouble(sym,SYMBOL_ASK);
      double bid = SymbolInfoDouble(sym,SYMBOL_BID);
      if(point<=0 || ask<=0 || bid<=0) continue;

      // ====== Управление открытой ======
      if(hasPos)
      {
         // трейлинг
         ManageTrailing(sym, ptype, atr, op, sl, tp);

         // закрытие по противосигналу
         if(CloseOnOpposite)
         {
            if(ptype==POSITION_TYPE_BUY  && sig==SHORT) trade.PositionClose(sym);
            if(ptype==POSITION_TYPE_SELL && sig==LONG)  trade.PositionClose(sym);
         }
         continue; // открытки есть — новую не открываем
      }

      // ====== Открытие новой ======
      double stop   = atr * SL_ATR_Mult;
      double take   = atr * TP_ATR_Mult;
      double volume = CalcRiskVolume(sym, stop);
      if(volume<=0) continue;

      if(sig==LONG)
      {
         double sl_buy = NormalizeDouble(bid - stop, digits);
         double tp_buy = NormalizeDouble(bid + take, digits);
         trade.SetExpertMagicNumber(MagicNumber);
         trade.Buy(volume, sym, ask, sl_buy, tp_buy, "Metals LONG");
      }
      else if(sig==SHORT)
      {
         double sl_sell = NormalizeDouble(ask + stop, digits);
         double tp_sell = NormalizeDouble(ask - take, digits);
         trade.SetExpertMagicNumber(MagicNumber);
         trade.Sell(volume, sym, bid, sl_sell, tp_sell, "Metals SHORT");
      }
   }
}
