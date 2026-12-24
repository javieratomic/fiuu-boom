# Avisos de terceros

`rpg/nombres.rpgle` contiene la Adobe Glyph List y los nombres estándar de las fuentes CFF, tomados de
[fontTools](https://github.com/fonttools/fonttools) (MIT, texto en [licencias/fontTools.txt](licencias/fontTools.txt)). La Adobe Glyph List se distribuye con esta licencia:

> Copyright 2002-2019 Adobe (http://www.adobe.com/).
>
> Redistribution and use in source and binary forms, with or without modification, are permitted provided that the
> following conditions are met:
>
> Redistributions of source code must retain the above copyright notice, this list of conditions and the following
> disclaimer.
>
> Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following
> disclaimer in the documentation and/or other materials provided with the distribution.
>
> Neither the name of Adobe nor the names of its contributors may be used to endorse or promote products derived from
> this software without specific prior written permission.
>
> THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES,
> INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
> DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
> SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
> SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
> WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
> OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

`rpg/cmaps.rpgle` contiene los CMaps predefinidos de la norma (los de Adobe-GB1, Adobe-CNS1, Adobe-Japan1 y Adobe-Korea1),
de [cmap-resources](https://github.com/adobe-type-tools/cmap-resources) (BSD-3-Clause, las mismas condiciones de arriba;
Copyright 1990-2019 Adobe. All rights reserved.), y las codificaciones de Symbol y ZapfDingbats, datos de Adobe tomados
de [pdf.js](https://github.com/mozilla/pdf.js) (Apache-2.0, texto en [licencias/Apache-2.0.txt](licencias/Apache-2.0.txt)).

`rpg/brotlidic.rpgle` contiene el diccionario y las transformaciones de Brotli, que son datos de la norma (RFC 7932,
apéndices A y B); los publica también [google/brotli](https://github.com/google/brotli) (MIT, Copyright 2009, 2010,
2013-2016 by the Brotli Authors). El descompresor está escrito aquí.

La conversión de CMYK (`rpg/tintas.rpgle`) interpola entre 625 colores medidos en lo que dibuja PDFium; no lleva código suyo.

Las fuentes sin incrustar se leen de las del sistema (Arial, Times New Roman, Courier New, las de símbolos y las chinas,
japonesas y coreanas); aquí no hay ninguna fuente.
