package dev.orbe.ratio;

/** Calculadora da busca: + - × ÷ ^ %, parênteses e vírgula decimal ("12,5*3"). */
final class Calc {
    private final String s;
    private int i;

    private Calc(String s) { this.s = s; }

    /** Resultado, ou null se o texto não for uma conta (precisa ter ao menos um operador). */
    static Double eval(String in) {
        if (in == null) return null;
        String t = in.replace(" ", "").replace(',', '.').replace('×', '*').replace('x', '*').replace('X', '*')
            .replace('÷', '/').replace(':', '/');
        if (t.isEmpty() || !t.matches("[0-9.+\\-*/^%()]+") || !t.matches(".*[0-9].*")) return null;
        if (!t.substring(1).matches(".*[+\\-*/^%].*")) return null;
        try {
            Calc c = new Calc(t);
            double v = c.expr();
            if (c.i != t.length() || Double.isNaN(v) || Double.isInfinite(v)) return null;
            return v;
        } catch (RuntimeException e) {
            return null;
        }
    }

    static String format(double v) {
        if (Math.abs(v - Math.rint(v)) < 1e-9 && Math.abs(v) < 1e15) return String.valueOf((long) Math.rint(v));
        String r = String.format(java.util.Locale.ROOT, "%.10g", v);
        if (r.contains(".") && !r.contains("e")) r = r.replaceAll("0+$", "").replaceAll("\\.$", "");
        return r.replace('.', ',');
    }

    private char peek() { return i < s.length() ? s.charAt(i) : '\0'; }

    private double expr() {
        double v = term();
        while (peek() == '+' || peek() == '-') v = s.charAt(i++) == '+' ? v + term() : v - term();
        return v;
    }

    private double term() {
        double v = factor();
        while (peek() == '*' || peek() == '/') v = s.charAt(i++) == '*' ? v * factor() : v / factor();
        return v;
    }

    private double factor() {
        double v = unary();
        if (peek() == '^') { i++; v = Math.pow(v, factor()); }
        return v;
    }

    private double unary() {
        if (peek() == '-') { i++; return -unary(); }
        if (peek() == '+') { i++; return unary(); }
        double v;
        if (peek() == '(') {
            i++;
            v = expr();
            if (peek() != ')') throw new IllegalStateException();
            i++;
        } else {
            int st = i;
            while (Character.isDigit(peek()) || peek() == '.') i++;
            if (st == i) throw new IllegalStateException();
            v = Double.parseDouble(s.substring(st, i));
        }
        if (peek() == '%') { i++; v /= 100; }
        return v;
    }
}
