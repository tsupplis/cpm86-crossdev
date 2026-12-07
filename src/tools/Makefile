all: ../../bin/doscat ../../bin/hexcom ../../bin/hexpat

../../bin/doscat: doscat.c
	$${CC:-$(CC)} -o ../../bin/doscat doscat.c

../../bin/hexpat: hexpat.c
	$${CC:-$(CC)} -o ../../bin/hexpat hexpat.c

../../bin/hexcom: hexcom.c
	$${CC:-$(CC)} -o ../../bin/hexcom hexcom.c

clean:
	rm -f *.o
	rm -f ../../bin/doscat
	rm -f ../../bin/hexcom
	rm -f ../../bin/hexpat
