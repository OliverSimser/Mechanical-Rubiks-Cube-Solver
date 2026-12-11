import java.util.*;

/** Kociemba two-phase solver with a selectable set of turnable faces (all 6, or 5 with D never turned). */
public class FiveFaceSolver {
    static final String[] FACE = {"U", "R", "F", "D", "L", "B"};
    static final String[] SUFFIX = {"", "2", "'"};

    // Quarter turns in Kociemba's cubie convention.
    // Corners: URF UFL ULB UBR DFR DLF DBL DRB.  Edges: UR UF UL UB DR DF DL DB FR FL BL BR.
    static final int[][] BCP = {
        {3, 0, 1, 2, 4, 5, 6, 7}, {4, 1, 2, 0, 7, 5, 6, 3}, {1, 5, 2, 3, 0, 4, 6, 7},
        {0, 1, 2, 3, 5, 6, 7, 4}, {0, 2, 6, 3, 4, 1, 5, 7}, {0, 1, 3, 7, 4, 5, 2, 6}};
    static final int[][] BCO = {
        {0, 0, 0, 0, 0, 0, 0, 0}, {2, 0, 0, 1, 1, 0, 0, 2}, {1, 2, 0, 0, 2, 1, 0, 0},
        {0, 0, 0, 0, 0, 0, 0, 0}, {0, 1, 2, 0, 0, 2, 1, 0}, {0, 0, 1, 2, 0, 0, 2, 1}};
    static final int[][] BEP = {
        {3, 0, 1, 2, 4, 5, 6, 7, 8, 9, 10, 11}, {8, 1, 2, 3, 11, 5, 6, 7, 4, 9, 10, 0},
        {0, 9, 2, 3, 4, 8, 6, 7, 1, 5, 10, 11}, {0, 1, 2, 3, 5, 6, 7, 4, 8, 9, 10, 11},
        {0, 1, 10, 3, 4, 5, 9, 7, 8, 2, 6, 11}, {0, 1, 2, 11, 4, 5, 6, 10, 8, 9, 3, 7}};
    static final int[][] BEO = {
        {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0},
        {0, 1, 0, 0, 0, 1, 0, 0, 1, 1, 0, 0}, {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0},
        {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, {0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 1, 1}};

    static final class Cube {
        int[] cp = {0, 1, 2, 3, 4, 5, 6, 7}, co = new int[8];
        int[] ep = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11}, eo = new int[12];

        Cube copy() {
            Cube c = new Cube();
            c.cp = cp.clone(); c.co = co.clone(); c.ep = ep.clone(); c.eo = eo.clone();
            return c;
        }

        void multiply(Cube b) {
            int[] ncp = new int[8], nco = new int[8], nep = new int[12], neo = new int[12];
            for (int i = 0; i < 8; i++) { ncp[i] = cp[b.cp[i]]; nco[i] = (co[b.cp[i]] + b.co[i]) % 3; }
            for (int i = 0; i < 12; i++) { nep[i] = ep[b.ep[i]]; neo[i] = (eo[b.ep[i]] + b.eo[i]) % 2; }
            cp = ncp; co = nco; ep = nep; eo = neo;
        }

        boolean solved() {
            for (int i = 0; i < 8; i++) if (cp[i] != i || co[i] != 0) return false;
            for (int i = 0; i < 12; i++) if (ep[i] != i || eo[i] != 0) return false;
            return true;
        }

        int twist() { int t = 0; for (int i = 0; i < 7; i++) t = 3 * t + co[i]; return t; }
        int flip() { int f = 0; for (int i = 0; i < 11; i++) f = 2 * f + eo[i]; return f; }

        void setTwist(int t) {
            int s = 0;
            for (int i = 6; i >= 0; i--) { co[i] = t % 3; t /= 3; s += co[i]; }
            co[7] = (3 - s % 3) % 3;
        }

        void setFlip(int f) {
            int s = 0;
            for (int i = 10; i >= 0; i--) { eo[i] = f % 2; f /= 2; s += eo[i]; }
            eo[11] = s % 2;
        }

        int slice() {   // which 4 positions hold the FR FL BL BR edges, order ignored
            int r = 0, k = 0;
            for (int j = 0; j < 12; j++) if (ep[j] >= 8) { k++; r += C[j][k]; }
            return r;
        }

        void setSlice(int r) {
            boolean[] in = new boolean[12];
            for (int k = 4; k >= 1; k--) {
                int p = k - 1;
                while (p + 1 < 12 && C[p + 1][k] <= r) p++;
                in[p] = true; r -= C[p][k];
            }
            int s = 8, o = 0;
            for (int j = 0; j < 12; j++) ep[j] = in[j] ? s++ : o++;
        }
    }

    static final int[][] C = new int[13][13];
    static {
        for (int n = 0; n < 13; n++) { C[n][0] = 1; for (int k = 1; k <= n; k++) C[n][k] = C[n - 1][k - 1] + C[n - 1][k]; }
    }

    static int rank(int[] a, int off, int n, int base) {
        int r = 0;
        for (int i = 0; i < n; i++) {
            int smaller = 0;
            for (int j = i + 1; j < n; j++) if (a[off + j] < a[off + i]) smaller++;
            r = r * (n - i) + smaller;
        }
        return r;
    }

    static void unrank(int r, int[] a, int off, int n, int base) {
        int[] d = new int[n];
        for (int i = n - 1; i >= 0; i--) { d[i] = r % (n - i); r /= (n - i); }
        List<Integer> avail = new ArrayList<>();
        for (int i = 0; i < n; i++) avail.add(base + i);
        for (int i = 0; i < n; i++) a[off + i] = avail.remove(d[i]);
    }

    static final Cube[] MOVE = new Cube[18];
    static {
        for (int f = 0; f < 6; f++) {
            Cube q = new Cube();
            q.cp = BCP[f].clone(); q.co = BCO[f].clone(); q.ep = BEP[f].clone(); q.eo = BEO[f].clone();
            Cube acc = new Cube();
            for (int k = 0; k < 3; k++) { acc.multiply(q); MOVE[3 * f + k] = acc.copy(); }
        }
    }

    static final int N_TWIST = 2187, N_FLIP = 2048, N_SLICE = 495, N_PERM8 = 40320, N_SP = 24;
    static final int[][] twistMove = new int[N_TWIST][18], flipMove = new int[N_FLIP][18], sliceMove = new int[N_SLICE][18];
    static final int[][] cornMove = new int[N_PERM8][18], ud8Move = new int[N_PERM8][18], spMove = new int[N_SP][18];
    static final boolean[] G1_MOVE = new boolean[18];
    static {
        for (int m = 0; m < 18; m++) G1_MOVE[m] = (m / 3 == 0 || m / 3 == 3 || m % 3 == 1);
        Cube c = new Cube();
        for (int i = 0; i < N_TWIST; i++) for (int m = 0; m < 18; m++) {
            Cube x = new Cube(); x.setTwist(i); x.multiply(MOVE[m]); twistMove[i][m] = x.twist();
        }
        for (int i = 0; i < N_FLIP; i++) for (int m = 0; m < 18; m++) {
            Cube x = new Cube(); x.setFlip(i); x.multiply(MOVE[m]); flipMove[i][m] = x.flip();
        }
        for (int i = 0; i < N_SLICE; i++) for (int m = 0; m < 18; m++) {
            Cube x = new Cube(); x.setSlice(i); x.multiply(MOVE[m]); sliceMove[i][m] = x.slice();
        }
        for (int i = 0; i < N_PERM8; i++) for (int m = 0; m < 18; m++) {
            Cube x = new Cube(); unrank(i, x.cp, 0, 8, 0); x.multiply(MOVE[m]); cornMove[i][m] = rank(x.cp, 0, 8, 0);
            if (G1_MOVE[m]) {
                Cube y = new Cube(); unrank(i, y.ep, 0, 8, 0); y.multiply(MOVE[m]); ud8Move[i][m] = rank(y.ep, 0, 8, 0);
            } else ud8Move[i][m] = -1;
        }
        for (int i = 0; i < N_SP; i++) for (int m = 0; m < 18; m++) {
            Cube x = new Cube(); unrank(i, x.ep, 8, 4, 8);
            if (G1_MOVE[m]) { x.multiply(MOVE[m]); spMove[i][m] = rank(x.ep, 8, 4, 8); } else spMove[i][m] = -1;
        }
    }
    static final int SLICE_SOLVED = new Cube().slice();

    final int[] p1Moves, p2Moves;
    final byte[] pTS, pFS, pCS, pES;

    FiveFaceSolver(boolean[] faceAllowed) {
        List<Integer> a = new ArrayList<>(), b = new ArrayList<>();
        for (int m = 0; m < 18; m++) if (faceAllowed[m / 3]) { a.add(m); if (G1_MOVE[m]) b.add(m); }
        p1Moves = a.stream().mapToInt(Integer::intValue).toArray();
        p2Moves = b.stream().mapToInt(Integer::intValue).toArray();
        pTS = prune(twistMove, sliceMove, N_TWIST, N_SLICE, 0, SLICE_SOLVED, p1Moves);
        pFS = prune(flipMove, sliceMove, N_FLIP, N_SLICE, 0, SLICE_SOLVED, p1Moves);
        pCS = prune(cornMove, spMove, N_PERM8, N_SP, 0, 0, p2Moves);
        pES = prune(ud8Move, spMove, N_PERM8, N_SP, 0, 0, p2Moves);
    }

    static byte[] prune(int[][] m1, int[][] m2, int n1, int n2, int s1, int s2, int[] moves) {
        byte[] t = new byte[n1 * n2];
        Arrays.fill(t, (byte) -1);
        t[s1 * n2 + s2] = 0;
        for (int depth = 0, added = 1; added > 0; depth++) {
            added = 0;
            for (int i = 0; i < t.length; i++) {
                if (t[i] != depth) continue;
                int a = i / n2, b = i % n2;
                for (int m : moves) {
                    int j = m1[a][m] * n2 + m2[b][m];
                    if (t[j] == -1) { t[j] = (byte) (depth + 1); added++; }
                }
            }
        }
        return t;
    }

    static boolean blocked(int m, int last) {
        if (last < 0) return false;
        int f = m / 3, lf = last / 3;
        return f == lf || (f % 3 == lf % 3 && f < lf);
    }

    Cube start;
    final int[] sol = new int[64];
    int best;
    int[] bestSeq;
    long deadline, nodes;

    /** Returns the shortest solution found within the time limit (always at least one solution). */
    int[] solve(Cube c, long timeMs) {
        start = c; best = 60; bestSeq = null; nodes = 0;
        deadline = System.nanoTime() + timeMs * 1_000_000L;
        int t = c.twist(), f = c.flip(), s = c.slice();
        int lb = Math.max(pTS[t * N_SLICE + s], pFS[f * N_SLICE + s]);
        for (int d1 = lb; d1 < best; d1++) if (phase1(t, f, s, d1, 0, -1)) break;
        return bestSeq;
    }

    boolean timeUp() { return bestSeq != null && (++nodes & 0xFFF) == 0 && System.nanoTime() > deadline; }

    boolean phase1(int t, int f, int s, int togo, int n, int last) {
        if (timeUp()) return true;
        if (togo == 0) {
            if (t == 0 && f == 0 && s == SLICE_SOLVED && (n == 0 || !G1_MOVE[last])) phase2Start(n);
            return false;
        }
        for (int m : p1Moves) {
            if (blocked(m, last)) continue;
            int t2 = twistMove[t][m], f2 = flipMove[f][m], s2 = sliceMove[s][m];
            if (Math.max(pTS[t2 * N_SLICE + s2], pFS[f2 * N_SLICE + s2]) > togo - 1) continue;
            sol[n] = m;
            if (phase1(t2, f2, s2, togo - 1, n + 1, m)) return true;
        }
        return false;
    }

    void phase2Start(int n1) {
        int maxd = best - 1 - n1;
        if (maxd < 0) return;
        Cube c = start.copy();
        for (int i = 0; i < n1; i++) c.multiply(MOVE[sol[i]]);
        int corn = rank(c.cp, 0, 8, 0), ud = rank(c.ep, 0, 8, 0), sp = rank(c.ep, 8, 4, 8);
        int lb = Math.max(pCS[corn * N_SP + sp], pES[ud * N_SP + sp]);
        int last = n1 > 0 ? sol[n1 - 1] : -1;
        for (int d2 = lb; d2 <= maxd; d2++) {
            if (phase2(corn, ud, sp, d2, n1, last)) {
                best = n1 + d2;
                bestSeq = Arrays.copyOf(sol, best);
                return;
            }
        }
    }

    boolean phase2(int c, int e, int s, int togo, int n, int last) {
        if (togo == 0) return c == 0 && e == 0 && s == 0;
        for (int m : p2Moves) {
            if (blocked(m, last)) continue;
            int c2 = cornMove[c][m], e2 = ud8Move[e][m], s2 = spMove[s][m];
            if (Math.max(pCS[c2 * N_SP + s2], pES[e2 * N_SP + s2]) > togo - 1) continue;
            sol[n] = m;
            if (phase2(c2, e2, s2, togo - 1, n + 1, m)) return true;
        }
        return false;
    }

    static String text(int[] seq) {
        StringBuilder sb = new StringBuilder();
        for (int m : seq) sb.append(FACE[m / 3]).append(SUFFIX[m % 3]).append(' ');
        return sb.toString().trim();
    }

    static Cube apply(Cube c, String moves) {
        Cube x = c.copy();
        for (String tok : moves.trim().split("\\s+")) {
            int f = Arrays.asList(FACE).indexOf(tok.substring(0, 1));
            int k = tok.endsWith("2") ? 1 : tok.endsWith("'") ? 2 : 0;
            x.multiply(MOVE[3 * f + k]);
        }
        return x;
    }

    static Cube randomCube(Random rng) {
        Cube c = new Cube();
        unrank(rng.nextInt(N_PERM8), c.cp, 0, 8, 0);
        unrank(rng.nextInt(479001600), c.ep, 0, 12, 0);
        if (parity(c.cp) != parity(c.ep)) { int t = c.ep[0]; c.ep[0] = c.ep[1]; c.ep[1] = t; }
        c.setTwist(rng.nextInt(N_TWIST));
        c.setFlip(rng.nextInt(N_FLIP));
        return c;
    }

    static int parity(int[] a) {
        int p = 0;
        for (int i = 0; i < a.length; i++) for (int j = i + 1; j < a.length; j++) if (a[j] < a[i]) p ^= 1;
        return p;
    }

    public static void main(String[] args) {
        // sanity checks on the move model
        Cube id = new Cube();
        System.out.println("R U R' U' x6 = identity : " + apply(id, "R U R' U' R U R' U' R U R' U' R U R' U' R U R' U' R U R' U'").solved());
        Cube dA = apply(id, "D"), dB = apply(id, "R L' F2 B2 R L' U L R' B2 F2 L R'");
        System.out.println("D == R L' F2 B2 R L' U L R' B2 F2 L R' : " + (Arrays.equals(dA.cp, dB.cp)
            && Arrays.equals(dA.co, dB.co) && Arrays.equals(dA.ep, dB.ep) && Arrays.equals(dA.eo, dB.eo)));
        int order = 0; Cube x = id.copy();
        do { x = apply(x, "R U"); order++; } while (!x.solved());
        System.out.println("order of (R U) = " + order + " (expected 105)");

        int n = args.length > 0 ? Integer.parseInt(args[0]) : 50;
        long[] limits = args.length > 1 ? Arrays.stream(args[1].split(",")).mapToLong(Long::parseLong).toArray()
                                        : new long[]{100, 1000};
        boolean[][] configs = {{true, true, true, true, true, true}, {true, true, true, false, true, true}};
        String[] names = {"6 faces", "5 faces (no D)"};
        for (int ci = 0; ci < 2; ci++) {
            long t0 = System.nanoTime();
            FiveFaceSolver s = new FiveFaceSolver(configs[ci]);
            int maxP1 = 0, maxP2 = 0;
            for (byte b : s.pTS) maxP1 = Math.max(maxP1, b);
            for (byte b : s.pFS) maxP1 = Math.max(maxP1, b);
            for (byte b : s.pCS) maxP2 = Math.max(maxP2, b);
            for (byte b : s.pES) maxP2 = Math.max(maxP2, b);
            System.out.printf("%n=== %s ===  tables built in %.1f s (phase-1 depth up to %d, phase-2 up to %d)%n",
                names[ci], (System.nanoTime() - t0) / 1e9, maxP1, maxP2);
            for (long lim : limits) {
                Random rng = new Random(20261208);
                int[] hist = new int[40];
                int sum = 0, max = 0, bad = 0, usedD = 0;
                for (int i = 0; i < n; i++) {
                    Cube c = randomCube(rng);
                    int[] seq = s.solve(c, lim);
                    Cube check = c.copy();
                    for (int m : seq) { check.multiply(MOVE[m]); if (m / 3 == 3) usedD++; }
                    if (!check.solved()) bad++;
                    sum += seq.length; max = Math.max(max, seq.length); hist[seq.length]++;
                }
                StringBuilder h = new StringBuilder();
                for (int L = 0; L < hist.length; L++) if (hist[L] > 0) h.append(L).append(":").append(hist[L]).append("  ");
                System.out.printf("time limit %4d ms : avg %.2f  max %d  verified %d/%d  D moves used %d   [%s]%n",
                    lim, (double) sum / n, max, n - bad, n, usedD, h.toString().trim());
            }
        }
    }
}
