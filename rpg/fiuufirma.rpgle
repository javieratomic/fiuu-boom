**FREE
// fiuufirma: firmas con certificado en un PDF.
//   fiuufirma comprueba FICHERO.pdf [--raices ANCLAS.pem]
ctl-opt main(main);

/copy base.rpgle
/copy sistema_$SO.rpgle
/copy flate.rpgle
/copy inflahilos.rpgle
/copy infla.rpgle
/copy pdf.rpgle
/copy filtros.rpgle
/copy brotlidic.rpgle
/copy brotli.rpgle
/copy xref.rpgle
/copy arbol.rpgle
/copy cifra.rpgle
/copy tablas.rpgle
/copy sinpintar.rpgle
/copy grandes.rpgle
/copy resumen.rpgle
/copy rsa.rpgle
/copy curvas.rpgle
/copy der.rpgle
/copy json.rpgle
/copy x509.rpgle
/copy cms.rpgle
/copy revisiones.rpgle
/copy comprueba.rpgle

dcl-c VI_CPU 60.0;             // segundos de trabajo, como mucho

dcl-proc vigia;                // un PDF hecho con mala idea puede pedir mas trabajo del que cabe en la vida de nadie
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dow segundosCpu() < VI_CPU;
    duerme(250000);
  enddo;
  di('{"error":"se tarda demasiado"}');
  vacia(*null);
  acaba(2);
  return *null;
end-proc;

dcl-proc ayuda;
  di('fiuufirma: firmas con certificado en un PDF');
  di('');
  di('  fiuufirma comprueba FICHERO.pdf [--raices ANCLAS.pem]');
  di('');
  di('Escribe una linea JSON por firma. Acaba con 0 si todas estan integras y detras de ninguna hay cambios que puedan alterar');
  di('lo que se ve; con 1 si alguna no; con 2 si no se ha podido comprobar o no hay ninguna. Con --raices, ademas, el certificado');
  di('de quien firma tiene que llegar a una de ellas, con todos en fecha hoy.');
  di('No mira si los certificados estan revocados: haria falta preguntar en la red. La hora es la que declara quien firma.');
  di('El DNI electronico y las demas tarjetas quedan fuera.');
end-proc;

dcl-proc esOrden;
  dcl-pi *n ind;
    a     pointer value;
    texto pointer value options(*string);
  end-pi;
  return largoC(a) = largoC(texto) and iguales(a : texto : largoC(texto)) = 0;
end-proc;

dcl-proc main;
  dcl-pi *n int(10);
    argc int(10) value;
    argv pointer value;
  end-pi;
  dcl-s args pointer dim(1) based(argv);
  dcl-s id   int(20);
  dcl-s i    int(10);
  dcl-s fich pointer inz(*null);
  dcl-s raices pointer inz(*null);
  if argc < 3;
    ayuda();
    return 2;
  endif;
  fzPrepara();
  piPrepara();
  cvPrepara();
  if not esOrden(args(2) : 'comprueba');
    ayuda();
    return 2;
  endif;
  i = 3;
  dow i <= argc;
    if esOrden(args(i) : '--raices') and i < argc and raices = *null;
      i += 1;
      raices = args(i);
    elseif fich = *null;
      fich = args(i);
    else;
      ayuda();
      return 2;
    endif;
    i += 1;
  enddo;
  if fich = *null;
    ayuda();
    return 2;
  endif;
  hiloCrear(%addr(id) : %paddr(vigia) : *null);
  return comprueba(fich : raices);
end-proc;
