#!/usr/bin/env python3
"""rpgc: compilador de un subconjunto de RPG IV (formato libre) a C.

    python rpgc.py entrada.rpgle salida.c

Diferencias con el RPG de IBM i, a propósito:
la aritmética entera y float(4) se hace en el tipo de los operandos (como C),
sin decimal intermedio ni comprobación de desbordamiento. Extensiones: %shl y %shr
(desplazar bits), %si(condición : a : b), %ceros(x) (ceros por la derecha de un
uns(20) que no sea 0), %delante(x) (los de la izquierda), %bits(x) (cuántos unos), $SO en un /copy, que vale windows, linux o macos (variable de entorno SO),
`for i = 1 to N junto;` (N constante, potencia de 2: el bucle entero va en una sola instruccion de N carriles, repartida
en los registros que hagan falta; sin esto, clang lo desenrolla antes de vectorizar y en ARM lo deja a medias),
el tipo `ocho` (ocho enteros de 16 bits en un registro NEON) y %neon('nombre' : a : b...), que llama a esa funcion de
arm_neon.h (solo en fuentes de Mac, que siempre es ARM64), y /copy fuente.rpgle $X=valor..., que cambia $X por ese valor en lo copiado (el mismo código para dos tipos de dato).
"""
import os
import re
import sys

TOK = re.compile(r"""
    (?P<sp>\s+|//[^\n]*)
  | (?P<num>\d+\.\d*(?:[eE][+-]?\d+)?|\.\d+|\d+(?:[eE][+-]?\d+)?)
  | (?P<str>'(?:[^']|'')*')
  | (?P<id>(?:dcl|end|ctl)-[a-z]+|[%*]?[a-z_@\#$][a-z0-9_@\#$]*)
  | (?P<op>\*\*|<>|<=|>=|\+=|-=|\*=|/=|[-+*/()=<>:;.])
""", re.X | re.I)

ENT = {3: 8, 5: 16, 10: 32, 20: 64}
BLOQUE = {"if", "for", "dow", "dou", "select"}


class ErrorRPG(Exception):
    pass


def tipo_c(nombre, n):
    if nombre == "int":
        return f"int{ENT[n]}_t"
    if nombre == "uns":
        return f"uint{ENT[n]}_t"
    if nombre == "float":
        return {4: "float", 8: "double"}[n]
    return {"pointer": "void *", "ind": "bool", "char": "char", "ocho": "int16x8_t"}[nombre]


class Compilador:
    def __init__(self, ruta):
        self.t = []
        self.lee(ruta)
        self.t.append(("fin", "", f"{ruta}: fin"))
        self.p = 0
        self.ambitos = [{}]
        self.funcs = {}
        self.protos, self.globs, self.cuerpos = [], [], []
        self.neon = False
        self.llamadas = 0
        self.firmas_previas()

    def lee(self, ruta, cambios=()):
        """Trocea un fuente; `/copy otro.rpgle [$X=valor...]` mete otro en su sitio."""
        so = os.environ.get("SO", "windows" if os.name == "nt" else "macos")
        with open(ruta, encoding="utf-8") as f:
            lineas = f.read().split("\n")
        if lineas[0].strip().lower() != "**free":
            raise ErrorRPG(f"{ruta}: falta **FREE en la primera línea")
        for n, l in enumerate(lineas[1:], 2):
            donde = f"{os.path.basename(ruta)}:{n}"
            for a, b in cambios:
                l = l.replace(a, b)
            m = re.match(r"\s*/copy\s+(\S+)((?:\s+\$\w+=\S+)*)\s*$", l, re.I)
            if m:
                self.lee(os.path.join(os.path.dirname(ruta), m.group(1).replace("$so", so).replace("$SO", so)),
                         [x.split("=", 1) for x in m.group(2).split()])
                continue
            i = 0
            while i < len(l):
                m = TOK.match(l, i)
                if not m:
                    raise ErrorRPG(f"{donde}: no entiendo {l[i:i+12]!r}")
                if m.lastgroup != "sp":
                    v = m.group()
                    self.t.append((m.lastgroup, v if m.lastgroup == "str" else v.lower(), donde))
                i = m.end()

    def firmas_previas(self):
        """Primera pasada: los procedimientos se pueden usar antes de definirse."""
        for i, x in enumerate(self.t):
            if x[1] == "dcl-proc" and x[0] == "id":
                self.p = i + 1
                n = self.sig()
                self.es("export", "inline", "aparte")
                self.pide(";")
                ps = []
                if self.es("dcl-pi"):
                    self.es("*n")
                    ps = self.interfaz("end-pi")[2]
                if n in self.funcs:
                    self.error(f"{n} está definido dos veces")
                self.funcs[n] = (n + "_", ps)
        self.p = 0

    # --- utilidades
    @property
    def v(self):
        return self.t[self.p][1]

    def error(self, msg):
        raise ErrorRPG(f"{self.t[self.p][2]}: {msg} (en {self.v!r})")

    def sig(self):
        x = self.t[self.p]
        self.p += 1
        return x[1]

    def es(self, *vs):
        if self.t[self.p][0] != "str" and self.v in vs:
            return self.sig()
        return None

    def pide(self, x):
        if not self.es(x):
            self.error(f"esperaba {x!r}")

    def busca(self, n):
        for a in reversed(self.ambitos):
            if n in a:
                return a[n]
        self.error(f"{n!r} no está declarado")

    def es_func(self, n):
        """Una variable tapa al procedimiento que se llame igual."""
        return n in self.funcs and not any(n in a for a in self.ambitos)

    # --- declaraciones
    def tipo(self):
        n = self.sig()
        tam = 1
        if n not in ("pointer", "ind", "ocho"):
            self.pide("(")
            tam = int(self.sig())
            self.pide(")")
        return n, tam

    def variable(self):
        """dcl-s nombre tipo [dim(n)] [based(p)] [inz(x)] [static];"""
        nombre = self.sig()
        base, tam = self.tipo()
        c, dim, based, inz, estatica = tipo_c(base, tam), None, None, None, False
        while not self.es(";"):
            k = self.sig()
            if k == "static":
                estatica = True
                continue
            self.pide("(")
            e = self.expr()
            self.pide(")")
            if k == "dim":
                dim = e
            elif k == "based":
                based = e
            elif k == "inz":
                inz = e
            else:
                self.error(f"palabra clave {k!r} no soportada")
        if nombre in self.ambitos[-1]:
            self.error(f"{nombre} está declarada dos veces")
        self.ambitos[-1][nombre] = dict(c=c, dim=dim, based=based, tipo=base)
        if based:
            return ""
        pre = "static " if estatica or len(self.ambitos) == 1 else ""
        if dim:
            return f"{pre}_Alignas(64) {c} {nombre}_[{dim}]" + " = {0};"
        return f"{pre}{c} {nombre}_ = {inz or ('{0}' if base == 'ocho' else 0)};"

    def constante(self):
        n = self.sig()
        e = self.expr()
        self.pide(";")
        self.ambitos[-1][n] = dict(cte=e)

    def interfaz(self, cierre):
        """tipo de retorno opcional, palabras clave y parámetros hasta end-pr / end-pi."""
        ret, ext = "void", None
        while not self.es(";"):
            if self.es("extproc"):
                self.pide("(")
                ptr = self.t[self.p][0] == "id"      # un puntero a procedimiento, global: llama a quien apunte
                ext = self.sig().strip("'") + ("_*" if ptr else "")
                self.pide(")")
            else:
                ret = tipo_c(*self.tipo())
        ps = []
        while not self.es(cierre):
            n = self.sig()
            base, tam = self.tipo()
            valor = nopass = False
            while not self.es(";"):
                if self.es("value"):
                    valor = True
                elif self.es("options"):
                    self.pide("(")
                    while not self.es(")"):
                        if self.sig() == "*nopass":
                            nopass = True
                        self.es(":")
                else:
                    self.error("palabra clave de parámetro no soportada")
            ps.append((n, tipo_c(base, tam), valor, base, nopass))
        self.pide(";")
        return ret, ext, ps

    def firma(self, ret, nombre, ps):
        # *NOPASS marca donde empiezan los argumentos variables de una función de C
        args = []
        for n, c, val, _, nopass in ps:
            if nopass:
                args.append("...")
                break
            args.append(f"{c} {'' if val else '*'}{n}_")
        args = ", ".join(args)
        return f"{ret} {nombre}({args or 'void'})"

    def programa(self):
        # lo global primero: un procedimiento puede usar lo que se declara más abajo
        procs, vistos = [], {}
        while self.t[self.p][0] != "fin":
            if self.v in ("dcl-c", "dcl-s", "dcl-pr", "dcl-proc"):
                n = self.t[self.p + 1][1]
                if n in vistos:       # en ficheros distintos es facil no verlo, y C no siempre se queja
                    self.p += 1
                    self.error(f"nombre global repetido; ya estaba en {vistos[n]}")
                vistos[n] = self.t[self.p + 1][2]
            if self.es("ctl-opt"):
                while self.sig() != ";":
                    pass
            elif self.es("dcl-c"):
                self.constante()
            elif self.es("dcl-s"):
                self.globs.append(self.variable())
            elif self.es("dcl-pr"):
                n = self.sig()
                ret, ext, ps = self.interfaz("end-pr")
                if ext and ext.endswith("*"):
                    self.funcs[n] = (f"(({self.firma(ret, '(*)', ps)}){ext[:-1]})", ps)
                    continue
                self.funcs[n] = (ext or n + "_", ps)
                self.protos.append(self.firma(ret, ext or n + "_", ps) + ";")
            elif self.v == "dcl-proc":
                procs.append(self.p)
                while self.v != "end-proc" and self.t[self.p][0] != "fin":
                    self.p += 1
                while self.sig() != ";":
                    pass
            else:
                self.error("esperaba una declaración")
        for self.p in procs:
            self.pide("dcl-proc")
            self.procedimiento()
        if "main" in self.funcs:
            self.cuerpos.append("int main(int argc, char **argv) { return main_(argc, argv); }")
        return "\n".join(["/* Generado por rpgc.py: no editar. */", "#include <stdint.h>", "#include <stdbool.h>",
                          *(["#include <arm_neon.h>"] if self.neon else []),
                          "#define MIN(a,b) ((a)<(b)?(a):(b))", "#define MAX(a,b) ((a)>(b)?(a):(b))",
                          *self.protos, *[g for g in self.globs if g], *self.cuerpos, ""])

    def procedimiento(self):
        """Con `dcl-proc nombre inline;` (otra extensión) se copia donde se usa: vale de plantilla con argumentos constantes.
        Con `aparte` no se copia nunca: dentro de una rutina enorme, clang reparte mal los registros de un bucle."""
        n = self.sig()
        inline = {"inline": "inline __attribute__((always_inline)) ", "aparte": "__attribute__((noinline)) "}.get(
            self.es("export", "inline", "aparte"), "")
        self.pide(";")
        self.ambitos.append({})
        ret, ps = "void", []
        if self.es("dcl-pi"):
            self.es("*n")
            ret, _, ps = self.interfaz("end-pi")
        for q, c, val, base, _ in ps:
            self.ambitos[-1][q] = dict(c=c, dim=None, based=None, tipo=base, ref=not val)
        nc = n + "_"
        self.funcs[n] = (nc, ps)
        firma = "static " + inline + self.firma(ret, nc, ps)
        self.protos.append(firma + ";")
        lin = self.cuerpo("end-proc")
        self.pide("end-proc")
        if self.v != ";":
            self.sig()
        self.pide(";")
        self.ambitos.pop()
        self.cuerpos.append(firma + "\n{\n" + "\n".join("  " + x for x in lin) + "\n}")

    # --- instrucciones
    def cuerpo(self, *fines):
        out = []
        while self.v not in fines:
            if self.t[self.p][0] == "fin":
                self.error(f"falta {fines[0]}")
            out += self.instr()
        return out

    def instr(self):
        s = lambda xs: ["  " + x for x in xs]
        if self.es("dcl-s"):
            v = self.variable()
            return [v] if v else []
        if self.es("dcl-c"):
            self.constante()
            return []
        if self.es("if"):
            out = [f"if ({self.expr()}) {{"]
            self.pide(";")
            out += s(self.cuerpo("elseif", "else", "endif"))
            while self.es("elseif"):
                out.append(f"}} else if ({self.expr()}) {{")
                self.pide(";")
                out += s(self.cuerpo("elseif", "else", "endif"))
            if self.es("else"):
                self.pide(";")
                out += ["} else {"] + s(self.cuerpo("endif"))
            self.pide("endif")
            self.pide(";")
            return out + ["}"]
        if self.es("for"):
            v = self.lvalor()
            self.pide("=")
            ini, paso = self.expr(), "1"
            if self.es("by"):
                paso = self.expr()
            signo = "<="
            if self.es("downto"):
                signo = ">="
            else:
                self.pide("to")
            fin = self.expr()
            if self.es("by"):
                paso = self.expr()
            junto = self.es("junto")
            self.pide(";")
            op = "+=" if signo == "<=" else "-="
            out = [f"for ({v} = {ini}; {v} {signo} {fin}; {v} {op} {paso}) {{"] + s(self.cuerpo("endfor"))
            if junto:
                out.insert(0, f"\n#pragma clang loop vectorize_width({fin}) interleave_count(1) unroll(disable)\n")
            self.pide("endfor")
            self.pide(";")
            return out + ["}"]
        if self.es("dow"):
            out = [f"while ({self.expr()}) {{"]
            self.pide(";")
            out += s(self.cuerpo("enddo"))
            self.pide("enddo")
            self.pide(";")
            return out + ["}"]
        if self.es("return"):
            e = "" if self.v == ";" else " " + self.expr()
            self.pide(";")
            return [f"return{e};"]
        for k, c in (("leave", "break;"), ("iter", "continue;")):
            if self.es(k):
                self.pide(";")
                return [c]
        self.es("callp")
        if self.es_func(self.v):
            e = self.primario()
            self.pide(";")
            return [e + ";"]
        v = self.lvalor()
        op = self.sig()
        if op not in ("=", "+=", "-=", "*=", "/="):
            self.error("esperaba una asignación")
        e = self.expr()
        self.pide(";")
        return [f"{v} {op} {e};"]

    def lvalor(self):
        n = self.sig()
        d = self.busca(n)
        if "cte" in d:
            return d["cte"]
        if d.get("ref"):
            return f"(*{n}_)"
        nom = n + "_"
        if d["based"]:
            nom = f"(({d['c']} *){d['based']})"
        if d["dim"]:
            if self.es("("):
                i = self.expr()
                self.pide(")")
                return f"{nom}[({i})-1]"
            return nom
        return nom + "[0]" if d["based"] else nom

    # --- expresiones (precedencia de RPG)
    def expr(self):
        return self.binario(0)

    NIVELES = [{"or": "||"}, {"and": "&&"},
               {"=": "==", "<>": "!=", "<": "<", ">": ">", "<=": "<=", ">=": ">="},
               {"+": "+", "-": "-"}, {"*": "*", "/": "/"}]

    def binario(self, n):
        if n == len(self.NIVELES):
            return self.unario()
        a = self.binario(n + 1)
        while self.t[self.p][0] != "str" and self.v in self.NIVELES[n]:
            op = self.NIVELES[n][self.sig()]
            b = self.binario(n + 1)
            a = f"((double){a} / {b})" if op == "/" else f"({a} {op} {b})"
        return a

    def unario(self):
        if self.es("-"):
            return f"(-{self.unario()})"
        if self.es("not"):
            return f"(!{self.unario()})"
        return self.primario()

    def args(self):
        out = []
        if self.es("("):
            while not self.es(")"):
                out.append(self.expr())
                self.es(":")
        return out

    def primario(self):
        clase, v, _ = self.t[self.p]
        if clase == "num":
            return self.sig()
        if clase == "str":
            self.sig()
            while self.v == "+" and self.t[self.p + 1][0] == "str":      # 'a' + 'b'
                self.sig()
                v = v[:-1] + self.sig()[1:]
            crudo = v[1:-1].replace("''", "'").replace("\\", "\\\\").replace('"', '\\"')
            return f'"{crudo}"'
        if self.es("("):
            e = self.expr()
            self.pide(")")
            return f"({e})"
        if v in ("*on", "*off", "*null"):
            self.sig()
            return {"*on": "true", "*off": "false", "*null": "((void *)0)"}[v]
        if v.startswith("%"):
            return self.interna()
        if self.es_func(v):
            self.sig()
            nom, ps = self.funcs[v]
            self.llamadas += 1
            a = self.args()
            fijos = next((i for i, p in enumerate(ps) if p[4]), None)
            if fijos is not None and len(a) >= fijos:
                ps = ps[:fijos] + [(None, None, True, None, True)] * (len(a) - fijos)
            if len(a) != len(ps):
                self.error(f"{v}: esperaba {len(ps)} argumentos y hay {len(a)}")
            return f"{nom}({', '.join(x if p[2] else '&' + x for x, p in zip(a, ps))})"
        return self.lvalor()

    def interna(self):
        f = self.sig()
        if f == "%paddr":
            self.pide("(")
            n = self.sig()
            self.pide(")")
            return f"((void *){self.funcs[n][0]})"
        if f == "%addr" and self.v == "(":
            d = self.t[self.p + 1][1]
            if self.t[self.p + 2][1] == ")":
                d = self.busca(d)
                if d.get("based") and d["dim"]:      # la dirección de un array basado es su puntero
                    self.p += 3
                    return f"((void *){d['based']})"
        antes = self.llamadas
        a = self.args()
        dos = {"%div": "/", "%rem": "%", "%bitand": "&", "%bitor": "|", "%bitxor": "^", "%shl": "<<", "%shr": ">>"}
        if f in dos:
            return f"({a[0]} {dos[f]} {a[1]})"
        una = {"%int": "((int32_t)%s)", "%uns": "((uint32_t)%s)", "%float": "((double)%s)", "%addr": "((void *)&%s)",
               "%size": "((int32_t)sizeof(%s))", "%bitnot": "(~%s)", "%sqrt": "__builtin_sqrt(%s)",
               "%abs": "__builtin_fabs(%s)", "%ceros": "((int32_t)__builtin_ctzll(%s))",
               "%delante": "((int32_t)__builtin_clzll(%s))",
               "%bits": "((int32_t)__builtin_popcountll(%s))"}
        if f in una:
            return una[f] % a[0]
        if f == "%neon":                     # extensión: una instrucción de ARM, por su nombre en arm_neon.h
            self.neon = True
            return f"{a[0][1:-1]}({', '.join(a[1:])})"
        if f == "%si":                       # extensión: condición ? a : b
            return f"({a[0]} ? {a[1]} : {a[2]})"
        if f in ("%min", "%max"):
            if self.llamadas > antes:        # la macro repite el argumento que gana, y una rutina se llama una sola vez
                return f"({{ __auto_type izq = {a[0]}; __auto_type der = {a[1]}; {f[1:].upper()}(izq, der); }})"
            return f"{f[1:].upper()}({a[0]}, {a[1]})"
        self.error(f"función interna {f} no soportada")


if __name__ == "__main__":
    try:
        c = Compilador(sys.argv[1]).programa()
    except ErrorRPG as e:
        sys.exit(f"rpgc: {e}")
    with open(sys.argv[2], "w", encoding="utf-8", newline="\n") as f:
        f.write(c)
