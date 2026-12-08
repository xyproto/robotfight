tiny-fight: main.b
	brim -o $@ main.b

run: tiny-fight
	./tiny-fight

clean:
	rm -f tiny-fight

.PHONY: run clean
