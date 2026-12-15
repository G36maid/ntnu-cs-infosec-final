obj-m := poc.o

all:
	make -C "$(KSRC)" M="$(CURDIR)" modules

clean:
	make -C "$(KSRC)" M="$(CURDIR)" clean
