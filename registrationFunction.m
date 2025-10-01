function [tform, flag] = registrationFunction(basePoints, targetPoints)
    % Hyperparameters
    ransacIterations = 5000;  % Number of iterations for the RANSAC algorithm
    inlierThreshold = 5;  % Distance threshold for determining inliers

    % Perform matching
    [baseMatched, targetMatched] = matchKeypoints(basePoints, targetPoints);

    % Initialize the best inlier count and best model
    bestModel = struct('inliers', 0, 'tform', affine2d());

    % RANSAC loop
    for i = 1:ransacIterations
        % Select three random points
        indices = randperm(size(baseMatched, 1), 3);

        % Continue if the points are collinear
        while isCollinear(baseMatched(indices, :))
            indices = randperm(size(baseMatched, 1), 3);
        end

        % Try fitting the affine model
        try
            model = fitgeotrans(baseMatched(indices, :), targetMatched(indices, :), 'affine');
        catch
            fprintf('Problematic points are: \n');
            disp(baseMatched(indices, :));
            flag = 1;  % RANSAC failure
            tform = [];  % No transformation

            % Plot matched points and lines
            figure;
            plot(baseMatched(:, 1), baseMatched(:, 2), 'bo', 'MarkerSize', 10); hold on;
            plot(targetMatched(:, 1), targetMatched(:, 2), 'ro', 'MarkerSize', 10);
            for k = 1:size(baseMatched, 1)
                line([baseMatched(k, 1), targetMatched(k, 1)], [baseMatched(k, 2), targetMatched(k, 2)], 'Color', 'k');
            end
            % Plot problematic points with red 'X'
            plot(baseMatched(indices, 1), baseMatched(indices, 2), 'rx', 'MarkerSize', 15);
            title('Problematic points');
            hold off;
            return;  % Exit function
        end

        % Compute the inliers and update the best model if the current one is better
        inlierMask = computeInliers(baseMatched, targetMatched, model, inlierThreshold);
        numInliers = sum(inlierMask);
        if numInliers > bestModel.inliers
            bestModel.tform = model;
            bestModel.inliers = numInliers;
            bestModel.inlierIdx = inlierMask;
        end
    end

    % Print a success message
    fprintf('RANSAC successfully completed with %d inliers.\n', bestModel.inliers);

    % After RANSAC, we refine our model by using all the inliers
    if bestModel.inliers == 0
        error('No suitable model was found. Maybe the inlier threshold is too small.');
    end

    % Compute final transformation using all inliers from the best model
    tform = fitgeotrans(baseMatched(bestModel.inlierIdx, :), targetMatched(bestModel.inlierIdx, :), 'affine');

    flag = 0;  % RANSAC success

    % Plot matched points and corresponding lines
figure;
plot(baseMatched(:, 1), baseMatched(:, 2), 'bo', 'MarkerSize', 10); hold on;
plot(targetMatched(:, 1), targetMatched(:, 2), 'ro', 'MarkerSize', 10);

for k = 1:size(baseMatched, 1)
    line([baseMatched(k, 1), targetMatched(k, 1)], [baseMatched(k, 2), targetMatched(k, 2)], 'Color', 'k');
end

plot(baseMatched(bestModel.inlierIdx, 1), baseMatched(bestModel.inlierIdx, 2), 'go', 'MarkerSize', 15); hold off;
title('All matched points');


    function [baseMatched, targetMatched] = matchKeypoints(basePoints, targetPoints)
        % Check if basePoints and targetPoints have the same number of keypoints
        if size(basePoints, 1) ~= size(targetPoints, 1)
            error('Number of basePoints and targetPoints must be the same for ordered matching.');
        end

    % Initialize matched keypoints lists
        baseMatched = basePoints;
        targetMatched = targetPoints;
    end


    function collinear = isCollinear(points)
        % Check if 3 points are collinear
        area = abs(0.5 * det([points(1, :), 1; points(2, :), 1; points(3, :), 1]));
        collinear = area < 1e-10;
    end

    function inlierMask = computeInliers(baseMatched, targetMatched, model, threshold)
        % Compute the distance from the transformed base points to the target points
        transformedPoints = transformPointsForward(model, baseMatched);
        dists = sqrt(sum((transformedPoints - targetMatched).^2, 2));

        % Determine inliers
        inlierMask = dists <= threshold;
    end
end


