
FROM python:3.12-slim

WORKDIR /app

RUN apt-get update && apt-get install -y \
    flex \
    bison \
    gcc \
    && rm -rf /var/lib/apt/lists/*

COPY l.l y.y codegen.c codegen.h ./

RUN lex l.l && \
    yacc -d y.y && \
    gcc lex.yy.c y.tab.c codegen.c -o NexC

COPY server.py ./

ENV PORT=10000

EXPOSE 10000

CMD ["python", "server.py"]
