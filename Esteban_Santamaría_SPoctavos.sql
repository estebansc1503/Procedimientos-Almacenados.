CREATE OR ALTER PROCEDURE sp_GenerarOctavos
    @IdCampeonato INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @IdFaseGrupos INT, @IdFaseOctavos INT;

    -- Obtener IDs de fases
    SELECT @IdFaseGrupos = Id FROM Fase WHERE Fase = 'Grupos';
    SELECT @IdFaseOctavos = Id FROM Fase WHERE Fase = 'Octavos' OR Fase = 'Octavos de Final';

    IF @IdFaseGrupos IS NULL
    BEGIN
        PRINT ' No existe la fase "Grupos".';
        RETURN;
    END;

    IF @IdFaseOctavos IS NULL
    BEGIN
        INSERT INTO Fase(Fase) VALUES('Octavos');
        SET @IdFaseOctavos = SCOPE_IDENTITY();
    END;

    -- Calcular posiciones por grupo y guardarlas en una tabla variable
 
    DECLARE @Posiciones TABLE (
        IdGrupo INT,
        IdPais INT,
        Puntos INT,
        GolesAFavor INT,
        GolesContra INT,
        Posicion INT
    );

    ;WITH Resultados AS (
        SELECT 
            GP.IdGrupo,
            P.Id AS IdPais,
            SUM(
                CASE 
                    WHEN (E.IdPais1 = P.Id AND ISNULL(E.Goles1,0) > ISNULL(E.Goles2,0)) OR 
                         (E.IdPais2 = P.Id AND ISNULL(E.Goles2,0) > ISNULL(E.Goles1,0)) THEN 3
                    WHEN ISNULL(E.Goles1,0) = ISNULL(E.Goles2,0) THEN 1
                    ELSE 0 
                END
            ) AS Puntos,
            SUM(
                CASE 
                    WHEN E.IdPais1 = P.Id THEN ISNULL(E.Goles1,0) 
                    WHEN E.IdPais2 = P.Id THEN ISNULL(E.Goles2,0) 
                    ELSE 0 
                END
            ) AS GolesAFavor,
            SUM(
                CASE 
                    WHEN E.IdPais1 = P.Id THEN ISNULL(E.Goles2,0) 
                    WHEN E.IdPais2 = P.Id THEN ISNULL(E.Goles1,0) 
                    ELSE 0 
                END
            ) AS GolesContra
        FROM GrupoPais GP
        INNER JOIN Pais P ON GP.IdPais = P.Id
        INNER JOIN Grupo G ON G.Id = GP.IdGrupo AND G.IdCampeonato = @IdCampeonato
        INNER JOIN Encuentro E ON E.IdCampeonato = @IdCampeonato 
                               AND E.IdFase = @IdFaseGrupos
                               AND (E.IdPais1 = P.Id OR E.IdPais2 = P.Id)
        GROUP BY GP.IdGrupo, P.Id
    )
    INSERT INTO @Posiciones (IdGrupo, IdPais, Puntos, GolesAFavor, GolesContra, Posicion)
    SELECT
        IdGrupo,
        IdPais,
        Puntos,
        GolesAFavor,
        GolesContra,
        ROW_NUMBER() OVER(
            PARTITION BY IdGrupo 
            ORDER BY Puntos DESC, (GolesAFavor - GolesContra) DESC, GolesAFavor DESC
        ) AS Posicion
    FROM Resultados;

 
    DECLARE @GrupoA INT, @GrupoB INT;
    DECLARE @IdPais1 INT, @IdPais2 INT, @IdEstadio INT;

    DECLARE curGrupos CURSOR LOCAL FAST_FORWARD FOR
        SELECT Id
        FROM Grupo
        WHERE IdCampeonato = @IdCampeonato
        ORDER BY Grupo;  

    OPEN curGrupos;

    FETCH NEXT FROM curGrupos INTO @GrupoA;

    WHILE @@FETCH_STATUS = 0
    BEGIN

        FETCH NEXT FROM curGrupos INTO @GrupoB;
        IF @@FETCH_STATUS <> 0 
        BEGIN
           
            BREAK;
        END;

        
        SELECT @IdPais1 = IdPais FROM @Posiciones WHERE IdGrupo = @GrupoA AND Posicion = 1;
        SELECT @IdPais2 = IdPais FROM @Posiciones WHERE IdGrupo = @GrupoB AND Posicion = 2;

        IF @IdPais1 IS NOT NULL AND @IdPais2 IS NOT NULL
        BEGIN
            SELECT TOP 1 @IdEstadio = Id FROM Estadio ORDER BY NEWID();
            INSERT INTO Encuentro (IdPais1, IdPais2, IdFase, IdCampeonato, IdEstadio)
            VALUES (@IdPais1, @IdPais2, @IdFaseOctavos, @IdCampeonato, @IdEstadio);
        END

        
        SELECT @IdPais1 = IdPais FROM @Posiciones WHERE IdGrupo = @GrupoA AND Posicion = 2;
        SELECT @IdPais2 = IdPais FROM @Posiciones WHERE IdGrupo = @GrupoB AND Posicion = 1;

        IF @IdPais1 IS NOT NULL AND @IdPais2 IS NOT NULL
        BEGIN
            SELECT TOP 1 @IdEstadio = Id FROM Estadio ORDER BY NEWID();
            INSERT INTO Encuentro (IdPais1, IdPais2, IdFase, IdCampeonato, IdEstadio)
            VALUES (@IdPais1, @IdPais2, @IdFaseOctavos, @IdCampeonato, @IdEstadio);
        END

        
        FETCH NEXT FROM curGrupos INTO @GrupoA; 
    END

    CLOSE curGrupos;
    DEALLOCATE curGrupos;

    PRINT ' Encuentros de octavos generados correctamente.';
END;