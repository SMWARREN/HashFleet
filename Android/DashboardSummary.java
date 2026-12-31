package app.hashfleet.preview;

import java.math.BigDecimal;
import java.math.BigInteger;
import java.math.RoundingMode;
import java.text.NumberFormat;

/** One snapshot in roster order. Filtering or sorting cards must not change fleet totals. */
final class DashboardSummary {
    final BigDecimal[] rates;
    final Counter accepted = new Counter(), rejected = new Counter();
    int asics, reporting, fallbackKnown, fallbackYes;
    private BigDecimal total = BigDecimal.ZERO;

    DashboardSummary(int size) { rates = new BigDecimal[size]; }

    void add(int index, boolean cpu, boolean hasReading, Object rate, Object good, Object bad, String fallback) {
        if (hasReading) reporting++;
        if (cpu) return;
        asics++;
        if (!hasReading) return;
        rates[index] = number(rate);
        if (rates[index] != null) total = total.add(rates[index]);
        accepted.add(good);
        rejected.add(bad);
        if ("Yes".equals(fallback) || "No".equals(fallback)) {
            fallbackKnown++;
            if ("Yes".equals(fallback)) fallbackYes++;
        }
    }

    /** Null means no denominator or no reading, never a zero-length reading. */
    BigDecimal percent(int index) {
        return rates[index] == null || total.signum() == 0 ? null :
            rates[index].movePointRight(2).divide(total, 1, RoundingMode.HALF_UP);
    }

    String allocation(int index) {
        BigDecimal p = percent(index);
        if (p == null) return rates[index] == null ? "Share not reported" : "No positive ASIC hashrate";
        return (p.signum() == 0 && rates[index].signum() > 0 ? "<0.1" : p.stripTrailingZeros().toPlainString()) + "% of reported ASIC hashrate";
    }

    private static BigDecimal number(Object value) {
        if (!(value instanceof Number)) return null;
        try {
            BigDecimal n = new BigDecimal(value.toString());
            return n.signum() < 0 ? null : n;
        } catch (NumberFormatException invalid) { return null; }
    }

    static final class Counter {
        private BigInteger sum = BigInteger.ZERO;
        int known;

        void add(Object raw) {
            BigDecimal n = number(raw);
            if (n == null) return;
            try {
                sum = sum.add(n.toBigIntegerExact());
                known++;
            } catch (ArithmeticException fractional) { /* Not a share count. */ }
        }

        String display(int asics) {
            return known == 0 ? "Not reported" : NumberFormat.getIntegerInstance().format(sum)
                + (known == asics ? "" : " (" + known + " of " + asics + " reporting)");
        }
    }
}
